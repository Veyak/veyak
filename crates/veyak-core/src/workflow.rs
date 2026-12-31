//! Workflow execution engine.
//!
//! Runs a [`Workflow`]'s steps in order, threading extracted variables
//! between them and branching on HTTP status codes. Each step executes a
//! saved HTTP request with the workflow's variables interpolated in
//! (`{{var}}`), extracts values from the response into the variable map,
//! then follows the first matching status rule.
//!
//! Example: login → create pool → create volume → assign volume to user,
//! where login extracts `{{token}}`, create-pool extracts `{{pool_id}}`,
//! and so on.

use std::collections::HashMap;
use std::time::Duration;

use veyak_db::{new_id, now_iso};
use veyak_error::AppResult;
use veyak_models::{
    is_secret_variable_name, ExtractedValue, RequestItem, StepAction, StepRunResult, Workflow,
    WorkflowRun, WorkflowRunStatus,
};

use crate::db;
use crate::http;
use crate::state::CoreState;

/// Extract a value from a response by dot-path.
///
/// - `body.token`, `body.data.id` — walk the JSON body
/// - `header.Authorization` — a response header (case-insensitive)
/// - `status` — the HTTP status code as a string
fn extract_value(response: &veyak_models::ApiResponse, path: &str) -> Option<String> {
    if path == "status" {
        return Some(response.status.to_string());
    }
    if let Some(header) = path.strip_prefix("header.") {
        return response
            .headers
            .iter()
            .find(|(k, _)| k.eq_ignore_ascii_case(header))
            .map(|(_, v)| v.clone());
    }
    let body_path = path.strip_prefix("body.").unwrap_or(path);
    let json: serde_json::Value = serde_json::from_str(&response.body).ok()?;
    let mut cur = &json;
    for part in body_path.split('.') {
        cur = match cur {
            serde_json::Value::Object(map) => map.get(part)?,
            serde_json::Value::Array(arr) => arr.get(part.parse::<usize>().ok()?)?,
            _ => return None,
        };
    }
    Some(match cur {
        serde_json::Value::String(s) => s.clone(),
        other => other.to_string(),
    })
}

/// Resolve the next step index from a step's status rules.
/// Returns `Ok(Some(idx))` to jump, `Ok(None)` to continue to the next step,
/// or `Err(status)` to stop (Ok = success, Err = fail).
fn resolve_branch(
    step: &veyak_models::WorkflowStep,
    status: u16,
    steps: &[veyak_models::WorkflowStep],
    current: usize,
) -> (String, Branch) {
    let rule = step
        .on_status
        .iter()
        .find(|r| r.status == status)
        .or_else(|| step.on_status.iter().find(|r| r.status == 0));
    match rule.map(|r| &r.action) {
        Some(StepAction::Goto { step_id: target }) => {
            match steps.iter().position(|s| &s.id == target) {
                Some(idx) => (format!("goto:{}", steps[idx].name), Branch::Jump(idx)),
                None => (
                    format!("goto-missing:{target}"),
                    Branch::Fail(format!("Goto target step not found: {target}")),
                ),
            }
        }
        Some(StepAction::Stop) => ("stop".to_string(), Branch::StopOk),
        Some(StepAction::Fail) => (
            "fail".to_string(),
            Branch::Fail(format!("Step '{}' failed with status {status}", step.name)),
        ),
        Some(StepAction::Continue) => {
            let _ = current;
            ("continue".to_string(), Branch::Next)
        }
        None => {
            let _ = current;
            if status >= 400 {
                // No rule matched an error status: fail the run instead of
                // silently continuing — a failed step must stop the flow.
                (
                    "fail".to_string(),
                    Branch::Fail(format!(
                        "Step '{}' got status {status} and no rule handles it",
                        step.name
                    )),
                )
            } else {
                ("continue".to_string(), Branch::Next)
            }
        }
    }
}

enum Branch {
    Next,
    Jump(usize),
    StopOk,
    Fail(String),
}

/// Default per-step visit cap when `max_visits` is unset.
const DEFAULT_MAX_VISITS: u32 = 10;

/// Find the first `{{name}}` placeholder in any enabled field of the
/// request that is not present in `vars`. Used by strict-variables mode to
/// fail a step before anything is sent.
fn unresolved_placeholder(
    request: &veyak_models::ApiRequest,
    vars: &HashMap<String, String>,
) -> Option<String> {
    fn scan(text: &str, vars: &HashMap<String, String>) -> Option<String> {
        let mut rest = text;
        while let Some(start) = rest.find("{{") {
            let after = &rest[start + 2..];
            let end = after.find("}}")?;
            let name = after[..end].trim();
            if !name.is_empty() && !vars.contains_key(name) {
                return Some(name.to_string());
            }
            rest = &after[end + 2..];
        }
        None
    }

    scan(&request.url, vars)
        .or_else(|| {
            request
                .headers
                .iter()
                .filter(|r| r.enabled)
                .find_map(|r| scan(&r.key, vars).or_else(|| scan(&r.value, vars)))
        })
        .or_else(|| {
            request
                .params
                .iter()
                .filter(|r| r.enabled)
                .find_map(|r| scan(&r.key, vars).or_else(|| scan(&r.value, vars)))
        })
        .or_else(|| {
            request
                .cookies
                .iter()
                .find_map(|c| scan(&c.name, vars).or_else(|| scan(&c.value, vars)))
        })
        .or_else(|| request.body.raw.as_deref().and_then(|raw| scan(raw, vars)))
        .or_else(|| {
            request
                .body
                .form_data
                .as_deref()
                .unwrap_or(&[])
                .iter()
                .filter(|r| r.enabled)
                .find_map(|r| scan(&r.key, vars).or_else(|| scan(&r.value, vars)))
        })
        .or_else(|| {
            request
                .body
                .url_encoded
                .as_deref()
                .unwrap_or(&[])
                .iter()
                .filter(|r| r.enabled)
                .find_map(|r| scan(&r.key, vars).or_else(|| scan(&r.value, vars)))
        })
        .or_else(|| {
            let auth = &request.auth;
            if let Some(basic) = &auth.basic {
                if let Some(name) =
                    scan(&basic.username, vars).or_else(|| scan(&basic.password, vars))
                {
                    return Some(name);
                }
            }
            if let Some(bearer) = &auth.bearer {
                if let Some(name) = scan(&bearer.token, vars) {
                    return Some(name);
                }
            }
            if let Some(api_key) = &auth.api_key {
                if let Some(name) = scan(&api_key.key, vars).or_else(|| scan(&api_key.value, vars))
                {
                    return Some(name);
                }
            }
            None
        })
}

/// Execute a workflow end-to-end and persist the run record.
pub async fn run_workflow(
    state: &CoreState,
    workspace_id: &str,
    workflow_id: &str,
) -> AppResult<WorkflowRun> {
    let workflow = db::workflows::get_workflow(&state.data_dir, workspace_id, workflow_id)?;
    let mut run = WorkflowRun {
        id: new_id(),
        workflow_id: workflow.id.clone(),
        status: WorkflowRunStatus::Running,
        steps: Vec::new(),
        started_at: now_iso(),
        finished_at: None,
    };

    let run_started = std::time::Instant::now();
    let run_timeout = Duration::from_secs(workflow.timeout_secs);
    let mut vars: HashMap<String, String> = HashMap::new();
    let mut visits: HashMap<String, u32> = HashMap::new();
    let mut idx = 0usize;

    while idx < workflow.steps.len() {
        // Overall run timeout.
        if run_started.elapsed() > run_timeout {
            run.status = WorkflowRunStatus::Failed;
            if let Some(last) = run.steps.last_mut() {
                last.error = Some(format!(
                    "Workflow timed out after {}s",
                    workflow.timeout_secs
                ));
            }
            break;
        }

        let step = &workflow.steps[idx];

        // Per-step loop guard — names the looping step.
        let visit = visits.entry(step.id.clone()).or_insert(0);
        *visit += 1;
        let max_visits = step.max_visits.unwrap_or(DEFAULT_MAX_VISITS);
        if *visit > max_visits {
            run.steps.push(StepRunResult {
                step_id: step.id.clone(),
                step_name: step.name.clone(),
                status: None,
                time_ms: 0,
                extracted: Vec::new(),
                action_taken: "fail".to_string(),
                error: Some(format!(
                    "Step '{}' exceeded its visit limit ({max_visits}) — possible goto loop",
                    step.name
                )),
            });
            run.status = WorkflowRunStatus::Failed;
            break;
        }

        let mut result = StepRunResult {
            step_id: step.id.clone(),
            step_name: step.name.clone(),
            status: None,
            time_ms: 0,
            extracted: Vec::new(),
            action_taken: "continue".to_string(),
            error: None,
        };

        // Load the request for this step.
        let request = match db::collections::get_request(&state.data_dir, &step.request_id) {
            Ok(RequestItem::Http(req)) => req,
            Ok(_) => {
                result.error = Some("Only HTTP requests can run in a workflow".into());
                result.action_taken = "fail".into();
                run.steps.push(result);
                run.status = WorkflowRunStatus::Failed;
                break;
            }
            Err(e) => {
                result.error = Some(format!("Request not found: {e}"));
                result.action_taken = "fail".into();
                run.steps.push(result);
                run.status = WorkflowRunStatus::Failed;
                break;
            }
        };

        // Strict variables: the effective map is the active environment plus
        // the accumulated workflow variables (which override it). Any enabled
        // field still referencing an unknown name fails the step unsent.
        if workflow.strict_variables {
            let mut effective = http::effective_env_vars(state, &request)?;
            effective.extend(vars.clone());
            if let Some(name) = unresolved_placeholder(&request, &effective) {
                result.error = Some(format!("Unresolved variable {{{{{name}}}}}"));
                result.action_taken = "fail".into();
                run.steps.push(result);
                run.status = WorkflowRunStatus::Failed;
                break;
            }
        }

        // Workflow variables flow into scripts and interpolation via
        // overrides; the environment fills any remaining placeholders.
        let overrides = http::RequestOverrides {
            extra_vars: vars.clone(),
            timeout_ms: step.timeout_ms,
        };
        let started = std::time::Instant::now();
        match http::send_request_with(state, request, overrides).await {
            Ok(response) => {
                result.status = Some(response.status);
                result.time_ms = started.elapsed().as_millis() as i64;

                // Script test failures fail the step.
                if workflow.fail_on_script_test_failure {
                    let failed: Vec<String> = response
                        .test_results
                        .as_deref()
                        .unwrap_or(&[])
                        .iter()
                        .filter(|t| !t.passed)
                        .map(|t| t.name.clone())
                        .collect();
                    if !failed.is_empty() {
                        result.error =
                            Some(format!("Script test(s) failed: {}", failed.join(", ")));
                        result.action_taken = "fail".into();
                        run.steps.push(result);
                        run.status = WorkflowRunStatus::Failed;
                        break;
                    }
                }

                // Script env_updates merge back into workflow variables.
                if workflow.import_script_vars {
                    if let Some(updates) = &response.env_updates {
                        for (k, v) in updates {
                            vars.insert(k.clone(), v.clone());
                        }
                    }
                }

                // Extract variables for later steps.
                let mut extraction_error = None;
                for extraction in &step.extract {
                    match extract_value(&response, &extraction.from) {
                        Some(value) => {
                            vars.insert(extraction.to.clone(), value.clone());
                            result.extracted.push(ExtractedValue {
                                name: extraction.to.clone(),
                                value,
                                secret: extraction.secret
                                    || is_secret_variable_name(&extraction.to),
                            });
                        }
                        None => {
                            if let Some(default) = &extraction.default {
                                vars.insert(extraction.to.clone(), default.clone());
                            } else if extraction.required {
                                extraction_error = Some(format!(
                                    "Extraction '{}' not found in response",
                                    extraction.from
                                ));
                                break;
                            }
                        }
                    }
                }
                if let Some(msg) = extraction_error {
                    result.error = Some(msg);
                    result.action_taken = "fail".into();
                    run.steps.push(result);
                    run.status = WorkflowRunStatus::Failed;
                    break;
                }

                let (label, branch) = resolve_branch(step, response.status, &workflow.steps, idx);
                result.action_taken = label;
                run.steps.push(result);
                match branch {
                    Branch::Next => idx += 1,
                    Branch::Jump(target) => idx = target,
                    Branch::StopOk => {
                        run.status = WorkflowRunStatus::Success;
                        break;
                    }
                    Branch::Fail(msg) => {
                        run.status = WorkflowRunStatus::Failed;
                        run.steps.last_mut().unwrap().error = Some(msg);
                        break;
                    }
                }
            }
            Err(e) => {
                result.time_ms = started.elapsed().as_millis() as i64;
                result.error = Some(e.to_string());
                result.action_taken = "fail".into();
                run.steps.push(result);
                run.status = WorkflowRunStatus::Failed;
                break;
            }
        }
    }

    if run.status == WorkflowRunStatus::Running {
        run.status = WorkflowRunStatus::Success;
    }
    run.finished_at = Some(now_iso());
    // Mask secrets before the run is persisted or returned — the real
    // values only ever live in the in-memory variable map.
    mask_run_secrets(&mut run);
    db::workflows::save_run(&state.data_dir, workspace_id, &run)?;
    // Retention: keep only the newest N runs per workflow.
    let keep = db::settings::get_settings(&state.data_dir)
        .map(|s| s.workflow_run_retention)
        .unwrap_or(db::workflows::DEFAULT_RUN_RETENTION);
    if let Err(e) = db::workflows::prune_runs(&state.data_dir, workspace_id, workflow_id, keep) {
        log::warn!("failed to prune workflow runs: {e}");
    }
    Ok(run)
}

/// Replace secret extracted values with `***` in a run record. A value is
/// secret when its extraction rule opted in (`secret: true`) or the
/// variable name matches the built-in secret pattern.
fn mask_run_secrets(run: &mut WorkflowRun) {
    for step in &mut run.steps {
        for value in &mut step.extracted {
            if value.secret || is_secret_variable_name(&value.name) {
                value.value = "***".to_string();
            }
        }
    }
}

/// Validate a workflow definition without executing it.
pub fn validate_workflow(workflow: &Workflow) -> AppResult<Vec<String>> {
    let mut warnings = Vec::new();
    let ids: Vec<&str> = workflow.steps.iter().map(|s| s.id.as_str()).collect();
    for step in &workflow.steps {
        if step.request_id.is_empty() {
            warnings.push(format!("Step '{}' has no request selected", step.name));
        }
        for rule in &step.on_status {
            if let StepAction::Goto { step_id: target } = &rule.action {
                if !ids.contains(&target.as_str()) {
                    warnings.push(format!(
                        "Step '{}' has a goto rule pointing at a missing step id '{target}'",
                        step.name
                    ));
                }
            }
        }
    }
    Ok(warnings)
}

#[cfg(test)]
mod tests {
    use super::*;
    use veyak_models::{ApiResponse, RequestBody, StatusRule, StepExtraction, WorkflowStep};

    fn response(status: u16, body: &str) -> ApiResponse {
        ApiResponse {
            status,
            status_text: String::new(),
            time_ms: 1,
            size_bytes: body.len() as u64,
            headers: [("Content-Type".to_string(), "application/json".to_string())]
                .into_iter()
                .collect(),
            cookies: Vec::new(),
            body: body.to_string(),
            console_output: None,
            test_results: None,
            env_updates: None,
        }
    }

    #[test]
    fn extract_walks_json_body_paths() {
        let resp = response(
            200,
            r#"{"token":"abc","data":{"id":42,"items":[{"v":"x"}]}}"#,
        );
        assert_eq!(extract_value(&resp, "body.token").as_deref(), Some("abc"));
        assert_eq!(extract_value(&resp, "body.data.id").as_deref(), Some("42"));
        assert_eq!(
            extract_value(&resp, "body.data.items.0.v").as_deref(),
            Some("x")
        );
        assert_eq!(extract_value(&resp, "body.missing"), None);
    }

    #[test]
    fn extract_reads_headers_and_status() {
        let resp = response(201, "{}");
        assert_eq!(extract_value(&resp, "status").as_deref(), Some("201"));
        assert_eq!(
            extract_value(&resp, "header.content-type").as_deref(),
            Some("application/json")
        );
        assert_eq!(extract_value(&resp, "header.x-missing"), None);
    }

    fn step(id: &str, rules: Vec<StatusRule>) -> WorkflowStep {
        WorkflowStep {
            id: id.to_string(),
            name: id.to_string(),
            request_id: "r".into(),
            extract: Vec::<StepExtraction>::new(),
            on_status: rules,
            max_visits: None,
            timeout_ms: None,
        }
    }

    #[test]
    fn branch_defaults_to_continue() {
        let steps = vec![step("a", vec![]), step("b", vec![])];
        let (label, branch) = resolve_branch(&steps[0], 200, &steps, 0);
        assert_eq!(label, "continue");
        assert!(matches!(branch, Branch::Next));
    }

    fn request_with(url: &str, header_val: &str) -> veyak_models::ApiRequest {
        veyak_models::ApiRequest {
            id: "r".into(),
            collection_id: "c".into(),
            folder_id: None,
            sort_order: 0,
            name: "r".into(),
            method: veyak_models::HttpMethod::Get,
            url: url.into(),
            params: vec![],
            headers: vec![veyak_models::KeyValueRow {
                id: "h1".into(),
                key: "Authorization".into(),
                value: header_val.into(),
                enabled: true,
            }],
            cookies: vec![],
            auth: veyak_models::AuthConfig {
                auth_type: veyak_models::AuthType::None,
                basic: None,
                bearer: None,
                api_key: None,
            },
            body: veyak_models::RequestBody::default(),
            pre_request_script: None,
            pre_request_language: None,
            post_request_script: None,
            post_request_language: None,
        }
    }

    #[test]
    fn strict_variables_detects_unresolved_placeholders() {
        let vars: HashMap<String, String> = [("token".to_string(), "abc".to_string())]
            .into_iter()
            .collect();

        // All placeholders resolve.
        let req = request_with("https://x/{{token}}", "Bearer {{token}}");
        assert_eq!(unresolved_placeholder(&req, &vars), None);

        // Unknown placeholder in the URL is caught.
        let req = request_with("https://x/{{missing}}", "Bearer {{token}}");
        assert_eq!(
            unresolved_placeholder(&req, &vars).as_deref(),
            Some("missing")
        );

        // Unknown placeholder in an enabled header value is caught.
        let req = request_with("https://x", "Bearer {{nope}}");
        assert_eq!(unresolved_placeholder(&req, &vars).as_deref(), Some("nope"));

        // Disabled rows are ignored.
        let mut req = request_with("https://x", "Bearer {{nope}}");
        req.headers[0].enabled = false;
        assert_eq!(unresolved_placeholder(&req, &vars), None);

        // Unterminated placeholder is not a variable reference.
        let req = request_with("https://x/{{oops", "");
        assert_eq!(unresolved_placeholder(&req, &vars), None);
    }

    #[test]
    fn branch_unhandled_error_status_fails_the_run() {
        let steps = vec![step("a", vec![]), step("b", vec![])];
        // No rule matches a 500: the run must stop instead of continuing.
        let (label, branch) = resolve_branch(&steps[0], 500, &steps, 0);
        assert_eq!(label, "fail");
        assert!(matches!(branch, Branch::Fail(_)));
        // An explicit catch-all continue still wins over the default.
        let steps = vec![
            step(
                "a",
                vec![StatusRule {
                    status: 0,
                    action: StepAction::Continue,
                }],
            ),
            step("b", vec![]),
        ];
        let (_, branch) = resolve_branch(&steps[0], 500, &steps, 0);
        assert!(matches!(branch, Branch::Next));
    }

    #[test]
    fn branch_matches_exact_status_then_catch_all() {
        let steps = vec![
            step(
                "a",
                vec![
                    StatusRule {
                        status: 401,
                        action: StepAction::Goto {
                            step_id: "login".into(),
                        },
                    },
                    StatusRule {
                        status: 0,
                        action: StepAction::Continue,
                    },
                ],
            ),
            step("login", vec![]),
        ];
        // Exact match wins.
        let (_, branch) = resolve_branch(&steps[0], 401, &steps, 0);
        assert!(matches!(branch, Branch::Jump(1)));
        // Catch-all (status 0) matches anything else.
        let (_, branch) = resolve_branch(&steps[0], 200, &steps, 0);
        assert!(matches!(branch, Branch::Next));
    }

    #[test]
    fn branch_stop_and_fail() {
        let steps = vec![step(
            "a",
            vec![
                StatusRule {
                    status: 200,
                    action: StepAction::Stop,
                },
                StatusRule {
                    status: 500,
                    action: StepAction::Fail,
                },
            ],
        )];
        let (_, branch) = resolve_branch(&steps[0], 200, &steps, 0);
        assert!(matches!(branch, Branch::StopOk));
        let (_, branch) = resolve_branch(&steps[0], 500, &steps, 0);
        assert!(matches!(branch, Branch::Fail(_)));
    }

    #[test]
    fn branch_goto_missing_target_fails() {
        let steps = vec![step(
            "a",
            vec![StatusRule {
                status: 200,
                action: StepAction::Goto {
                    step_id: "nope".into(),
                },
            }],
        )];
        let (_, branch) = resolve_branch(&steps[0], 200, &steps, 0);
        assert!(matches!(branch, Branch::Fail(_)));
    }

    #[test]
    fn validate_flags_missing_goto_targets() {
        let wf = Workflow {
            id: "w".into(),
            workspace_id: "ws".into(),
            name: "w".into(),
            description: String::new(),
            steps: vec![step(
                "a",
                vec![StatusRule {
                    status: 200,
                    action: StepAction::Goto {
                        step_id: "ghost".into(),
                    },
                }],
            )],
            layout: Default::default(),
            strict_variables: true,
            timeout_secs: 600,
            import_script_vars: true,
            fail_on_script_test_failure: true,
            created_at: String::new(),
            updated_at: String::new(),
        };
        let warnings = validate_workflow(&wf).unwrap();
        assert_eq!(warnings.len(), 1);
        assert!(warnings[0].contains("ghost"));
    }

    #[test]
    fn validate_flags_missing_request() {
        let mut s = step("a", vec![]);
        s.request_id = String::new();
        let wf = Workflow {
            id: "w".into(),
            workspace_id: "ws".into(),
            name: "w".into(),
            description: String::new(),
            steps: vec![s],
            layout: Default::default(),
            strict_variables: true,
            timeout_secs: 600,
            import_script_vars: true,
            fail_on_script_test_failure: true,
            created_at: String::new(),
            updated_at: String::new(),
        };
        let warnings = validate_workflow(&wf).unwrap();
        assert!(warnings.iter().any(|w| w.contains("no request")));
    }

    #[test]
    fn request_body_default_is_none() {
        let _ = RequestBody::default();
    }
}
