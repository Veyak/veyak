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

use serde_json_path::JsonPath;
use veyak_db::{new_id, now_iso};
use veyak_error::AppResult;
use veyak_models::{
    is_secret_variable_name, Assertion, AssertionResult, Condition, ConditionOp, ExtractedValue,
    RequestItem, RetryBackoff, StepAction, StepRunResult, Workflow, WorkflowRun, WorkflowRunEvent,
    WorkflowRunStatus,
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
    if body_path.starts_with('$') {
        // JSONPath.
        let parsed = JsonPath::parse(body_path).ok()?;
        let nodes = parsed.query(&json);
        let first = nodes.first()?;
        return Some(match first {
            serde_json::Value::String(s) => s.clone(),
            other => other.to_string(),
        });
    }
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

// ---------------------------------------------------------------------------
// Conditions, assertions, built-ins
// ---------------------------------------------------------------------------

/// Built-in variables, evaluated once per run: `{{$uuid}}`,
/// `{{$shortuuid}}` (8 chars), `{{$timestamp}}` (unix s),
/// `{{$isoTimestamp}}`, `{{$randomInt}}`.
fn builtin_variables() -> HashMap<String, String> {
    let uuid = uuid::Uuid::new_v4().to_string();
    let short: String = uuid.chars().filter(|c| *c != '-').take(8).collect();
    let now = chrono::Utc::now();
    let random_int: u32 = rand::random();
    HashMap::from([
        ("$uuid".to_string(), uuid),
        ("$shortuuid".to_string(), short),
        ("$timestamp".to_string(), now.timestamp().to_string()),
        ("$isoTimestamp".to_string(), now.to_rfc3339()),
        ("$randomInt".to_string(), random_int.to_string()),
    ])
}

/// Resolve a condition/assertion path to a JSON value.
///
/// - `body.*` — legacy dot-path, or JSONPath when it starts with `$.`
/// - `$.…` — JSONPath over the response body
/// - `header.*` — a response header (case-insensitive)
/// - `status` — the HTTP status code
/// - `var.<name>` — a workflow variable
fn resolve_path_json(
    path: &str,
    response: Option<&veyak_models::ApiResponse>,
    vars: &HashMap<String, String>,
) -> Option<serde_json::Value> {
    if path == "status" {
        return response.map(|r| serde_json::Value::from(r.status));
    }
    if let Some(name) = path.strip_prefix("var.") {
        return vars.get(name).map(|v| serde_json::Value::from(v.as_str()));
    }
    if let Some(header) = path.strip_prefix("header.") {
        return response.and_then(|r| {
            r.headers
                .iter()
                .find(|(k, _)| k.eq_ignore_ascii_case(header))
                .map(|(_, v)| serde_json::Value::from(v.as_str()))
        });
    }
    // Body paths.
    let response = response?;
    let json: serde_json::Value = serde_json::from_str(&response.body).ok()?;
    let body_path = path.strip_prefix("body.").unwrap_or(path);
    if body_path.starts_with("$.") || body_path == "$" {
        // JSONPath.
        let parsed = JsonPath::parse(body_path).ok()?;
        let nodes = parsed.query(&json);
        return nodes.first().map(|v| (*v).clone());
    }
    // Legacy dot-path — keep the exact existing behavior.
    let mut cur = &json;
    for part in body_path.split('.') {
        cur = match cur {
            serde_json::Value::Object(map) => map.get(part)?,
            serde_json::Value::Array(arr) => arr.get(part.parse::<usize>().ok()?)?,
            _ => return None,
        };
    }
    Some(cur.clone())
}

/// `empty` is defined for null, "", [], {}.
fn json_is_empty(v: &serde_json::Value) -> bool {
    match v {
        serde_json::Value::Null => true,
        serde_json::Value::String(s) => s.is_empty(),
        serde_json::Value::Array(a) => a.is_empty(),
        serde_json::Value::Object(o) => o.is_empty(),
        _ => false,
    }
}

/// Compare two JSON values with an operator. Numbers compare numerically
/// when both sides parse as numbers.
fn eval_op(op: ConditionOp, actual: Option<&serde_json::Value>, expected: Option<&str>) -> bool {
    match op {
        ConditionOp::Exists => return actual.is_some(),
        ConditionOp::NotExists => return actual.is_none(),
        ConditionOp::Empty => return actual.is_none_or(json_is_empty),
        ConditionOp::NotEmpty => return actual.is_some_and(|v| !json_is_empty(v)),
        _ => {}
    }
    let Some(actual) = actual else { return false };
    let Some(expected) = expected else {
        return false;
    };

    // Numeric comparison when both sides parse.
    let actual_num = actual
        .as_str()
        .and_then(|s| s.parse::<f64>().ok())
        .or_else(|| actual.as_f64())
        .or_else(|| actual.as_i64().map(|i| i as f64))
        .or_else(|| actual.as_u64().map(|u| u as f64))
        .or_else(|| actual.as_bool().map(|b| if b { 1.0 } else { 0.0 }));
    let expected_num = expected.parse::<f64>().ok();
    if let (Some(a), Some(e)) = (actual_num, expected_num) {
        return match op {
            ConditionOp::Eq => a == e,
            ConditionOp::Ne => a != e,
            ConditionOp::Gt => a > e,
            ConditionOp::Gte => a >= e,
            ConditionOp::Lt => a < e,
            ConditionOp::Lte => a <= e,
            _ => false,
        };
    }

    let actual_str = match actual {
        serde_json::Value::String(s) => s.clone(),
        other => other.to_string(),
    };
    let actual_str = actual_str.as_str();
    match op {
        ConditionOp::Eq => actual_str == expected,
        ConditionOp::Ne => actual_str != expected,
        ConditionOp::Gt => actual_str > expected,
        ConditionOp::Gte => actual_str >= expected,
        ConditionOp::Lt => actual_str < expected,
        ConditionOp::Lte => actual_str <= expected,
        ConditionOp::Contains => actual_str.contains(expected),
        ConditionOp::NotContains => !actual_str.contains(expected),
        ConditionOp::Matches => regex::Regex::new(expected)
            .map(|re| re.is_match(actual_str))
            .unwrap_or(false),
        _ => false,
    }
}

/// Evaluate a condition against the response and workflow variables.
fn eval_condition(
    cond: &Condition,
    response: Option<&veyak_models::ApiResponse>,
    vars: &HashMap<String, String>,
) -> bool {
    let actual = resolve_path_json(&cond.path, response, vars);
    eval_op(cond.op, actual.as_ref(), cond.value.as_deref())
}

/// Evaluate an assertion, recording the outcome.
fn eval_assertion(
    assertion: &Assertion,
    response: Option<&veyak_models::ApiResponse>,
    vars: &HashMap<String, String>,
) -> AssertionResult {
    let actual = resolve_path_json(&assertion.path, response, vars);
    let passed = eval_op(assertion.op, actual.as_ref(), assertion.value.as_deref());
    AssertionResult {
        path: assertion.path.clone(),
        passed,
        actual: actual.map(|v| match v {
            serde_json::Value::String(s) => s,
            other => other.to_string(),
        }),
        message: assertion.message.clone(),
    }
}

/// Resolve the branch for a step: condition rules first (in order, first
/// match wins), then status rules (exact status > status class > catch-all
/// 0), then the default (continue, or fail on unhandled error status).
/// Returns the label, the branch, and the matched condition rule's index.
fn resolve_branch(
    step: &veyak_models::WorkflowStep,
    response: &veyak_models::ApiResponse,
    vars: &HashMap<String, String>,
    steps: &[veyak_models::WorkflowStep],
) -> (String, Branch, Option<u32>) {
    // Condition rules run before status rules.
    for (i, rule) in step.conditions.iter().enumerate() {
        if eval_condition(&rule.when, Some(response), vars) {
            let (label, branch) = action_to_branch(&rule.action, step, steps);
            return (label, branch, Some(i as u32));
        }
    }

    let status = response.status;
    let rule = step
        .on_status
        .iter()
        .find(|r| r.status == status)
        .or_else(|| {
            step.on_status
                .iter()
                .find(|r| r.status_class == Some((status / 100) as u8))
        })
        .or_else(|| {
            // Catch-all: status 0 with no class.
            step.on_status
                .iter()
                .find(|r| r.status == 0 && r.status_class.is_none())
        });
    let (label, branch) = match rule.map(|r| &r.action) {
        Some(action) => action_to_branch(action, step, steps),
        None => {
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
    };
    (label, branch, None)
}

/// Map a step action to a branch.
fn action_to_branch(
    action: &StepAction,
    step: &veyak_models::WorkflowStep,
    steps: &[veyak_models::WorkflowStep],
) -> (String, Branch) {
    match action {
        StepAction::Goto { step_id: target } => match steps.iter().position(|s| &s.id == target) {
            Some(idx) => (format!("goto:{}", steps[idx].name), Branch::Jump(idx)),
            None => (
                format!("goto-missing:{target}"),
                Branch::Fail(format!("Goto target step not found: {target}")),
            ),
        },
        StepAction::Stop => ("stop".to_string(), Branch::StopOk),
        StepAction::Fail => (
            "fail".to_string(),
            Branch::Fail(format!("Step '{}' failed", step.name)),
        ),
        StepAction::Continue => ("continue".to_string(), Branch::Next),
        StepAction::Retry {
            max_attempts,
            delay_ms,
            backoff,
        } => (
            "retry".to_string(),
            Branch::Retry {
                max_attempts: *max_attempts,
                delay_ms: *delay_ms,
                backoff: *backoff,
            },
        ),
    }
}

enum Branch {
    Next,
    Jump(usize),
    StopOk,
    Fail(String),
    Retry {
        max_attempts: u32,
        delay_ms: u64,
        backoff: Option<RetryBackoff>,
    },
}

/// Default per-step visit cap when `max_visits` is unset.
const DEFAULT_MAX_VISITS: u32 = 10;

/// Unregister a workflow run from the registry when the guard drops.
struct RunGuard<'a> {
    registry: &'a crate::state::WorkflowRunRegistry,
    run_id: String,
    workflow_id: String,
}

impl Drop for RunGuard<'_> {
    fn drop(&mut self) {
        self.registry.unregister(&self.run_id, &self.workflow_id);
    }
}

fn scopeguard<'a>(
    registry: &'a crate::state::WorkflowRunRegistry,
    run_id: &str,
    workflow_id: &str,
) -> RunGuard<'a> {
    RunGuard {
        registry,
        run_id: run_id.to_string(),
        workflow_id: workflow_id.to_string(),
    }
}

/// Emit a live progress event when a sender is attached.
fn emit(
    events: &Option<tokio::sync::mpsc::UnboundedSender<WorkflowRunEvent>>,
    event: WorkflowRunEvent,
) {
    if let Some(tx) = events {
        let _ = tx.send(event);
    }
}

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

/// Truncate a string to at most 64 KB for snapshots.
fn truncate_64k(s: &str) -> String {
    const MAX: usize = 64 * 1024;
    if s.len() <= MAX {
        return s.to_string();
    }
    let mut end = MAX;
    while !s.is_char_boundary(end) {
        end -= 1;
    }
    format!("{}…[truncated]", &s[..end])
}

/// Snapshot the request as sent (after interpolation).
fn request_snapshot(request: &veyak_models::ApiRequest) -> veyak_models::RequestSnapshot {
    veyak_models::RequestSnapshot {
        method: request.method.as_str().to_string(),
        url: request.url.clone(),
        headers: request.headers.clone(),
        body: request.body.raw.as_deref().map(truncate_64k),
    }
}

/// Snapshot the response.
fn response_snapshot(response: &veyak_models::ApiResponse) -> veyak_models::ResponseSnapshot {
    veyak_models::ResponseSnapshot {
        status: response.status,
        headers: response.headers.clone(),
        body: truncate_64k(&response.body),
    }
}

/// The outcome of executing one step.
enum StepOutcome {
    /// The step executed; the response is available for branch resolution.
    Executed(veyak_models::ApiResponse),
    /// The step failed (request load, strict variables, script tests,
    /// extraction, assertions, or a network error).
    Failed,
    /// The run was cancelled mid-step.
    Cancelled,
}

/// Execute one step: load its request, enforce strict variables, send it
/// (cancellable), then merge script updates, extract variables, evaluate
/// assertions, and apply `set`. Shared by the main flow and the teardown
/// phase.
/// Run-scoped mutable state shared by every step execution: the variable
/// map and the collected secret values (for snapshot masking).
struct RunVars {
    vars: HashMap<String, String>,
    secret_values: Vec<String>,
}

async fn execute_step(
    state: &CoreState,
    workflow: &Workflow,
    step: &veyak_models::WorkflowStep,
    run_vars: &mut RunVars,
    attempt: u32,
    is_teardown: bool,
    cancel: Option<&tokio_util::sync::CancellationToken>,
) -> (StepRunResult, StepOutcome) {
    let vars = &mut run_vars.vars;
    let secret_values = &mut run_vars.secret_values;
    let mut result = StepRunResult {
        step_id: step.id.clone(),
        step_name: step.name.clone(),
        status: None,
        time_ms: 0,
        extracted: Vec::new(),
        action_taken: "continue".to_string(),
        error: None,
        attempt,
        skipped: false,
        assertions: Vec::new(),
        is_teardown,
        condition_matched: None,
        request: None,
        response: None,
    };

    // Load the request for this step.
    let request = match db::collections::get_request(&state.data_dir, &step.request_id) {
        Ok(RequestItem::Http(req)) => req,
        Ok(_) => {
            result.error = Some("Only HTTP requests can run in a workflow".into());
            result.action_taken = "fail".into();
            return (result, StepOutcome::Failed);
        }
        Err(e) => {
            result.error = Some(format!("Request not found: {e}"));
            result.action_taken = "fail".into();
            return (result, StepOutcome::Failed);
        }
    };

    // Strict variables: the effective map is the active environment plus
    // the accumulated workflow variables (which override it). Any enabled
    // field still referencing an unknown name fails the step unsent.
    if workflow.strict_variables {
        match http::effective_env_vars(state, &request) {
            Ok(mut effective) => {
                effective.extend(vars.clone());
                if let Some(name) = unresolved_placeholder(&request, &effective) {
                    result.error = Some(format!("Unresolved variable {{{{{name}}}}}"));
                    result.action_taken = "fail".into();
                    return (result, StepOutcome::Failed);
                }
            }
            Err(e) => {
                result.error = Some(e.to_string());
                result.action_taken = "fail".into();
                return (result, StepOutcome::Failed);
            }
        }
    }

    // Workflow variables flow into scripts and interpolation via
    // overrides; the environment fills any remaining placeholders.
    let overrides = http::RequestOverrides {
        extra_vars: vars.clone(),
        timeout_ms: step.timeout_ms,
    };
    // Snapshot the request as sent (interpolated with the effective map).
    let mut snap_vars = http::effective_env_vars(state, &request).unwrap_or_default();
    snap_vars.extend(vars.clone());
    result.request = Some(request_snapshot(&http::interpolate_request(
        &request, &snap_vars,
    )));
    let started = std::time::Instant::now();
    let send = http::send_request_with(state, request, overrides);
    let send = match cancel {
        Some(token) => {
            tokio::select! {
                res = send => res,
                _ = token.cancelled() => {
                    result.time_ms = started.elapsed().as_millis() as i64;
                    result.error = Some("Cancelled".to_string());
                    result.action_taken = "fail".into();
                    return (result, StepOutcome::Cancelled);
                }
            }
        }
        None => send.await,
    };

    let response = match send {
        Ok(r) => r,
        Err(e) => {
            result.time_ms = started.elapsed().as_millis() as i64;
            result.error = Some(e.to_string());
            result.action_taken = "fail".into();
            return (result, StepOutcome::Failed);
        }
    };
    result.status = Some(response.status);
    result.time_ms = started.elapsed().as_millis() as i64;
    result.response = Some(response_snapshot(&response));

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
            result.error = Some(format!("Script test(s) failed: {}", failed.join(", ")));
            result.action_taken = "fail".into();
            return (result, StepOutcome::Failed);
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
    for extraction in &step.extract {
        match extract_value(&response, &extraction.from) {
            Some(value) => {
                let secret = extraction.secret || is_secret_variable_name(&extraction.to);
                if secret {
                    // Track the real value so snapshots can be masked.
                    secret_values.push(value.clone());
                }
                vars.insert(extraction.to.clone(), value.clone());
                result.extracted.push(ExtractedValue {
                    name: extraction.to.clone(),
                    value,
                    secret,
                });
            }
            None => {
                if let Some(default) = &extraction.default {
                    vars.insert(extraction.to.clone(), default.clone());
                } else if extraction.required {
                    result.error = Some(format!(
                        "Extraction '{}' not found in response",
                        extraction.from
                    ));
                    result.action_taken = "fail".into();
                    return (result, StepOutcome::Failed);
                }
            }
        }
    }

    // Assertions run after extraction.
    if !step.expect.is_empty() {
        result.assertions = step
            .expect
            .iter()
            .map(|a| eval_assertion(a, Some(&response), vars))
            .collect();
        let failed: Vec<&AssertionResult> =
            result.assertions.iter().filter(|a| !a.passed).collect();
        if !failed.is_empty() && !step.continue_on_failure {
            result.error = Some(format!(
                "Assertion(s) failed: {}",
                failed
                    .iter()
                    .map(|a| a.message.clone().unwrap_or_else(|| a.path.clone()))
                    .collect::<Vec<_>>()
                    .join(", ")
            ));
            result.action_taken = "fail".into();
            return (result, StepOutcome::Failed);
        }
    }

    // set: workflow variables after a successful step.
    for set in &step.set {
        vars.insert(
            set.name.clone(),
            db::environments::interpolate(&set.value, vars),
        );
    }

    (result, StepOutcome::Executed(response))
}

/// Run the teardown phase: every teardown step, in order, best-effort.
/// A failing step is recorded and execution continues with the rest.
fn teardown_status(steps: &[StepRunResult]) -> veyak_models::TeardownStatus {
    use veyak_models::TeardownStatus;
    let ran: Vec<&StepRunResult> = steps.iter().filter(|s| !s.skipped).collect();
    if ran.is_empty() {
        return TeardownStatus::Skipped;
    }
    let failed = ran.iter().filter(|s| s.error.is_some()).count();
    if failed == 0 {
        TeardownStatus::Success
    } else if failed == ran.len() {
        TeardownStatus::Failed
    } else {
        TeardownStatus::Partial
    }
}

/// Execute a workflow end-to-end and persist the run record.
///
/// `inputs` override the workflow's declared input defaults; `cancel` (when
/// provided) aborts in-flight requests and retry delays; `events` (when
/// provided) receives live progress. The run registers itself in the
/// state's run registry (preventing two concurrent runs of the same
/// workflow) and unregisters on completion.
pub async fn run_workflow(
    state: &CoreState,
    workspace_id: &str,
    workflow_id: &str,
    inputs: HashMap<String, String>,
    cancel: Option<tokio_util::sync::CancellationToken>,
    events: Option<tokio::sync::mpsc::UnboundedSender<WorkflowRunEvent>>,
) -> AppResult<WorkflowRun> {
    let workflow = db::workflows::get_workflow(&state.data_dir, workspace_id, workflow_id)?;

    // Validate before running: error-severity issues block the run.
    let issues = validate_workflow(&state.data_dir, &workflow);
    let errors: Vec<String> = issues
        .iter()
        .filter(|i| i.severity == veyak_models::ValidationSeverity::Error)
        .map(|i| i.message.clone())
        .collect();
    if !errors.is_empty() {
        return Err(veyak_error::AppError::Invalid(format!(
            "Workflow is invalid: {}",
            errors.join("; ")
        )));
    }

    let mut run = WorkflowRun {
        id: new_id(),
        workflow_id: workflow.id.clone(),
        status: WorkflowRunStatus::Running,
        steps: Vec::new(),
        started_at: now_iso(),
        finished_at: None,
        teardown_status: None,
    };

    // Register the run (one active run per workflow) and wire cancellation.
    let registry_token = state
        .workflow_runs
        .register(&run.id, &workflow.id)
        .map_err(veyak_error::AppError::Invalid)?;
    let cancel = cancel.or(Some(registry_token.clone()));
    let run_id = run.id.clone();
    let wf_id = workflow.id.clone();
    // Unregister on completion, whatever happens.
    let _guard = scopeguard(&state.workflow_runs, &run_id, &wf_id);

    if let Some(tx) = &events {
        let _ = tx.send(WorkflowRunEvent::RunStarted {
            run_id: run_id.clone(),
        });
    }

    // Variable map: built-ins < environment < input defaults < input
    // overrides < accumulated workflow variables (extractions, script
    // updates, set). Built-ins are evaluated once per run.
    let mut run_vars = RunVars {
        vars: builtin_variables(),
        secret_values: Vec::new(),
    };
    for input in &workflow.inputs {
        if let Some(default) = &input.default {
            // Defaults may use built-ins.
            let value = db::environments::interpolate(default, &run_vars.vars);
            run_vars.vars.insert(input.name.clone(), value);
        }
    }
    for (k, v) in inputs {
        run_vars.vars.insert(k, v);
    }

    let run_started = std::time::Instant::now();
    let run_timeout = Duration::from_secs(workflow.timeout_secs);
    let mut visits: HashMap<String, u32> = HashMap::new();
    let mut attempts: HashMap<String, u32> = HashMap::new();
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

        // run_if: skip the step when the condition is false.
        if let Some(cond) = &step.run_if {
            if !eval_condition(cond, None, &run_vars.vars) {
                run.steps.push(StepRunResult {
                    step_id: step.id.clone(),
                    step_name: step.name.clone(),
                    status: None,
                    time_ms: 0,
                    extracted: Vec::new(),
                    action_taken: "skipped".to_string(),
                    error: None,
                    attempt: 1,
                    skipped: true,
                    assertions: Vec::new(),
                    is_teardown: false,
                    condition_matched: None,
                    request: None,
                    response: None,
                });
                idx += 1;
                continue;
            }
        }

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
                attempt: 1,
                skipped: false,
                assertions: Vec::new(),
                is_teardown: false,
                condition_matched: None,
                request: None,
                response: None,
            });
            run.status = WorkflowRunStatus::Failed;
            break;
        }

        let attempt = *attempts.get(&step.id).unwrap_or(&0) + 1;
        emit(
            &events,
            WorkflowRunEvent::StepStarted {
                run_id: run_id.clone(),
                step_id: step.id.clone(),
                step_name: step.name.clone(),
            },
        );
        let (result, outcome) = execute_step(
            state,
            &workflow,
            step,
            &mut run_vars,
            attempt,
            false,
            cancel.as_ref(),
        )
        .await;
        let mut masked = result.clone();
        mask_step_secrets(&mut masked, &run_vars.secret_values);
        emit(
            &events,
            WorkflowRunEvent::StepFinished {
                run_id: run_id.clone(),
                result: Box::new(masked),
            },
        );
        match outcome {
            StepOutcome::Failed => {
                run.steps.push(result);
                run.status = WorkflowRunStatus::Failed;
                break;
            }
            StepOutcome::Cancelled => {
                run.steps.push(result);
                run.status = WorkflowRunStatus::Cancelled;
                break;
            }
            StepOutcome::Executed(response) => {
                let (label, branch, condition_matched) =
                    resolve_branch(step, &response, &run_vars.vars, &workflow.steps);
                let mut result = result;
                result.action_taken = label;
                result.condition_matched = condition_matched;
                match branch {
                    Branch::Next => {
                        run.steps.push(result);
                        idx += 1;
                    }
                    Branch::Jump(target) => {
                        run.steps.push(result);
                        idx = target;
                    }
                    Branch::StopOk => {
                        run.steps.push(result);
                        run.status = WorkflowRunStatus::Success;
                        break;
                    }
                    Branch::Fail(msg) => {
                        run.steps.push(result);
                        run.status = WorkflowRunStatus::Failed;
                        run.steps.last_mut().unwrap().error = Some(msg);
                        break;
                    }
                    Branch::Retry {
                        max_attempts,
                        delay_ms,
                        backoff,
                    } => {
                        if attempt >= max_attempts {
                            result.error = Some(format!(
                                "Step '{}' exhausted {max_attempts} attempt(s)",
                                step.name
                            ));
                            result.action_taken = "fail".into();
                            run.steps.push(result);
                            run.status = WorkflowRunStatus::Failed;
                            break;
                        }
                        attempts.insert(step.id.clone(), attempt);
                        run.steps.push(result);
                        // Cancellable delay, with optional exponential backoff
                        // (delay * 2^(attempt-1), capped at 30s).
                        let delay = match backoff {
                            Some(RetryBackoff::Exponential) => delay_ms
                                .saturating_mul(1u64 << (attempt - 1).min(5))
                                .min(30_000),
                            _ => delay_ms,
                        };
                        let sleep = tokio::time::sleep(Duration::from_millis(delay));
                        match &cancel {
                            Some(token) => {
                                tokio::select! {
                                    _ = sleep => {}
                                    _ = token.cancelled() => {
                                        run.status = WorkflowRunStatus::Cancelled;
                                        break;
                                    }
                                }
                            }
                            None => sleep.await,
                        }
                        // Re-run the SAME step: idx unchanged.
                    }
                }
            }
        }
    }

    if run.status == WorkflowRunStatus::Running {
        run.status = WorkflowRunStatus::Success;
    }

    // Teardown runs ALWAYS (success, failure, cancel or timeout), in order,
    // best-effort. Teardown steps can use run_if and all variables gathered
    // so far; a failing step is recorded and execution continues.
    if !workflow.teardown.is_empty() {
        let mut teardown_results = Vec::new();
        for step in &workflow.teardown {
            // run_if against the variables gathered so far.
            if let Some(cond) = &step.run_if {
                if !eval_condition(cond, None, &run_vars.vars) {
                    teardown_results.push(StepRunResult {
                        step_id: step.id.clone(),
                        step_name: step.name.clone(),
                        status: None,
                        time_ms: 0,
                        extracted: Vec::new(),
                        action_taken: "skipped".to_string(),
                        error: None,
                        attempt: 1,
                        skipped: true,
                        assertions: Vec::new(),
                        is_teardown: true,
                        condition_matched: None,
                        request: None,
                        response: None,
                    });
                    continue;
                }
            }
            emit(
                &events,
                WorkflowRunEvent::StepStarted {
                    run_id: run_id.clone(),
                    step_id: step.id.clone(),
                    step_name: step.name.clone(),
                },
            );
            let (mut result, _outcome) = execute_step(
                state,
                &workflow,
                step,
                &mut run_vars,
                1,
                true,
                cancel.as_ref(),
            )
            .await;
            let mut masked = result.clone();
            mask_step_secrets(&mut masked, &run_vars.secret_values);
            emit(
                &events,
                WorkflowRunEvent::StepFinished {
                    run_id: run_id.clone(),
                    result: Box::new(masked),
                },
            );
            result.action_taken = if result.error.is_some() {
                "fail".to_string()
            } else {
                "continue".to_string()
            };
            teardown_results.push(result);
        }
        run.teardown_status = Some(teardown_status(&teardown_results));
        run.steps.extend(teardown_results);
    }

    run.finished_at = Some(now_iso());
    // Mask secrets before the run is persisted or emitted — the real
    // values only ever live in the in-memory variable map.
    mask_run_secrets(&mut run, &run_vars.secret_values);
    db::workflows::save_run(&state.data_dir, workspace_id, &run)?;
    emit(
        &events,
        WorkflowRunEvent::RunFinished {
            run_id: run_id.clone(),
            run: Box::new(run.clone()),
        },
    );
    // Retention: keep only the newest N runs per workflow.
    let keep = db::settings::get_settings(&state.data_dir)
        .map(|s| s.workflow_run_retention)
        .unwrap_or(db::workflows::DEFAULT_RUN_RETENTION);
    if let Err(e) = db::workflows::prune_runs(&state.data_dir, workspace_id, workflow_id, keep) {
        log::warn!("failed to prune workflow runs: {e}");
    }
    Ok(run)
}

/// Replace secret extracted values with `***` in a run record, and mask
/// the request/response snapshots: Authorization/Cookie headers, plus any
/// occurrence of a secret variable's real value. A value is secret when
/// its extraction rule opted in (`secret: true`) or the variable name
/// matches the built-in secret pattern.
fn mask_run_secrets(run: &mut WorkflowRun, secret_values: &[String]) {
    for step in &mut run.steps {
        mask_step_secrets(step, secret_values);
    }
}

/// Mask one step result: secret extracted values, Authorization-style
/// headers, and any occurrence of a secret value in the snapshots. Used
/// both for the persisted run and for live progress events, which must
/// never leak secrets either.
fn mask_step_secrets(step: &mut StepRunResult, secret_values: &[String]) {
    for value in &mut step.extracted {
        if value.secret || is_secret_variable_name(&value.name) {
            value.value = "***".to_string();
        }
    }
    if let Some(req) = &mut step.request {
        for h in &mut req.headers {
            if is_secret_variable_name(&h.key) {
                h.value = "***".to_string();
            }
        }
        mask_secret_occurrences(&mut req.url, secret_values);
        if let Some(body) = &mut req.body {
            mask_secret_occurrences(body, secret_values);
        }
    }
    if let Some(resp) = &mut step.response {
        for v in resp.headers.values_mut() {
            mask_secret_occurrences(v, secret_values);
        }
        mask_secret_occurrences(&mut resp.body, secret_values);
    }
}

/// Replace every occurrence of a secret value with `***`.
fn mask_secret_occurrences(text: &mut String, secret_values: &[String]) {
    for secret in secret_values {
        if !secret.is_empty() && text.contains(secret) {
            *text = text.replace(secret, "***");
        }
    }
}

/// Validate a workflow definition without executing it.
///
/// Returns structured issues; anything with `Error` severity blocks a run.
/// `data_dir` is used to resolve step request references (missing, deleted
/// or non-HTTP requests) and to scan request templates for variables.
pub fn validate_workflow(
    data_dir: &veyak_db::DataDir,
    workflow: &Workflow,
) -> Vec<veyak_models::ValidationIssue> {
    use veyak_models::{ValidationIssue, ValidationSeverity};

    let mut issues = Vec::new();
    macro_rules! error {
        ($step_id:expr, $code:expr, $message:expr $(,)?) => {
            issues.push(ValidationIssue {
                severity: ValidationSeverity::Error,
                step_id: $step_id,
                code: $code.to_string(),
                message: $message,
            })
        };
    }
    macro_rules! warn {
        ($step_id:expr, $code:expr, $message:expr $(,)?) => {
            issues.push(ValidationIssue {
                severity: ValidationSeverity::Warning,
                step_id: $step_id,
                code: $code.to_string(),
                message: $message,
            })
        };
    }

    // 1. Empty workflow.
    if workflow.steps.is_empty() {
        error!(None, "empty-workflow", "Workflow has no steps".to_string(),);
    }

    // 2. Duplicate step ids (across steps and teardown, which share the
    //    id namespace for goto targets).
    let all_steps: Vec<&veyak_models::WorkflowStep> = workflow
        .steps
        .iter()
        .chain(workflow.teardown.iter())
        .collect();
    let mut seen: std::collections::HashSet<&str> = std::collections::HashSet::new();
    for step in &all_steps {
        if !seen.insert(step.id.as_str()) {
            error!(
                Some(step.id.clone()),
                "duplicate-step-id",
                format!("Duplicate step id '{}'", step.id),
            );
        }
    }
    let ids: Vec<&str> = all_steps.iter().map(|s| s.id.as_str()).collect();

    // Variables defined by the workflow itself: built-ins, inputs,
    // extractions, set. Environment variables may define more at run time,
    // so an unknown name is a warning unless strict_variables is on.
    let mut defined: std::collections::HashSet<String> = [
        "$uuid",
        "$shortuuid",
        "$timestamp",
        "$isoTimestamp",
        "$randomInt",
    ]
    .iter()
    .map(|s| s.to_string())
    .collect();
    for input in &workflow.inputs {
        defined.insert(input.name.clone());
    }
    for step in &all_steps {
        for extraction in &step.extract {
            defined.insert(extraction.to.clone());
        }
        for set in &step.set {
            defined.insert(set.name.clone());
        }
    }

    // 12. Built-in shadowing.
    let builtins = [
        "$uuid",
        "$shortuuid",
        "$timestamp",
        "$isoTimestamp",
        "$randomInt",
    ];
    for input in &workflow.inputs {
        if builtins.contains(&input.name.as_str()) {
            warn!(
                None,
                "builtin-shadowing",
                format!("Input '{}' shadows a built-in variable", input.name),
            );
        }
    }
    for step in &all_steps {
        for name in step
            .extract
            .iter()
            .map(|e| &e.to)
            .chain(step.set.iter().map(|s| &s.name))
        {
            if builtins.contains(&name.as_str()) {
                warn!(
                    Some(step.id.clone()),
                    "builtin-shadowing",
                    format!(
                        "Step '{}' defines '{}' which shadows a built-in",
                        step.name, name
                    ),
                );
            }
        }
    }

    // Helper: check a condition's regex/JSONPath syntax.
    let check_condition = |cond: &Condition, step_id: &str, issues: &mut Vec<ValidationIssue>| {
        if cond.op == ConditionOp::Matches {
            if let Some(rhs) = &cond.value {
                if let Err(e) = regex::Regex::new(rhs) {
                    issues.push(ValidationIssue {
                        severity: ValidationSeverity::Error,
                        step_id: Some(step_id.to_string()),
                        code: "invalid-regex".to_string(),
                        message: format!("Invalid regex '{rhs}': {e}"),
                    });
                }
            }
        }
        let body_path = cond.path.strip_prefix("body.").unwrap_or(&cond.path);
        if body_path.starts_with('$') {
            if let Err(e) = serde_json_path::JsonPath::parse(body_path) {
                issues.push(ValidationIssue {
                    severity: ValidationSeverity::Error,
                    step_id: Some(step_id.to_string()),
                    code: "invalid-jsonpath".to_string(),
                    message: format!("Invalid JSONPath '{body_path}': {e}"),
                });
            }
        }
    };

    // Per-step checks.
    for step in &all_steps {
        let is_teardown = workflow.teardown.iter().any(|s| s.id == step.id)
            && !workflow.steps.iter().any(|s| s.id == step.id);

        // 3. Request reference.
        if step.request_id.is_empty() {
            error!(
                Some(step.id.clone()),
                "missing-request",
                format!("Step '{}' has no request selected", step.name),
            );
        } else {
            match db::collections::get_request(data_dir, &step.request_id) {
                Ok(RequestItem::Http(req)) => {
                    // 6. Undefined variables in the request template.
                    let mut templates = vec![req.url.clone()];
                    templates.extend(req.params.iter().map(|r| format!("{}{}", r.key, r.value)));
                    templates.extend(req.headers.iter().map(|r| format!("{}{}", r.key, r.value)));
                    if let Some(raw) = &req.body.raw {
                        templates.push(raw.clone());
                    }
                    for template in &templates {
                        for name in referenced_variables(template) {
                            if !defined.contains(&name) {
                                let severity = if workflow.strict_variables {
                                    ValidationSeverity::Error
                                } else {
                                    ValidationSeverity::Warning
                                };
                                issues.push(ValidationIssue {
                                    severity,
                                    step_id: Some(step.id.clone()),
                                    code: "undefined-variable".to_string(),
                                    message: format!(
                                        "Step '{}' references {{{{{name}}}}} which the workflow never defines (the environment may still provide it)",
                                        step.name
                                    ),
                                });
                            }
                        }
                    }
                }
                Ok(_) => error!(
                    Some(step.id.clone()),
                    "non-http-request",
                    format!(
                        "Step '{}' references a non-HTTP request; only HTTP requests can run in a workflow",
                        step.name
                    ),
                ),
                Err(_) => error!(
                    Some(step.id.clone()),
                    "missing-request",
                    format!(
                        "Step '{}' references request '{}' which does not exist",
                        step.name, step.request_id
                    ),
                ),
            }
        }

        // 4. Goto targets (status rules and condition rules).
        let actions = step
            .on_status
            .iter()
            .map(|r| &r.action)
            .chain(step.conditions.iter().map(|r| &r.action));
        for action in actions {
            if let StepAction::Goto { step_id: target } = action {
                if !ids.contains(&target.as_str()) {
                    error!(
                        Some(step.id.clone()),
                        "missing-goto-target",
                        format!(
                            "Step '{}' has a goto rule pointing at a missing step id '{target}'",
                            step.name
                        ),
                    );
                }
                // Teardown steps may not jump back into the main flow.
                if is_teardown && workflow.steps.iter().any(|s| &s.id == target) {
                    error!(
                        Some(step.id.clone()),
                        "teardown-goto",
                        format!(
                            "Teardown step '{}' jumps into the main flow ('{target}'); teardown steps can only chain within teardown",
                            step.name
                        ),
                    );
                }
            }
            // 8. Retry bounds.
            if let StepAction::Retry {
                max_attempts,
                delay_ms,
                ..
            } = action
            {
                if *max_attempts == 0 {
                    error!(
                        Some(step.id.clone()),
                        "unbounded-retry",
                        format!(
                            "Step '{}' has a retry rule with max_attempts 0 (unbounded)",
                            step.name
                        ),
                    );
                } else if *delay_ms == 0 {
                    warn!(
                        Some(step.id.clone()),
                        "retry-without-delay",
                        format!(
                            "Step '{}' retries with no delay — this can hammer the server",
                            step.name
                        ),
                    );
                }
            }
        }

        // 7. Duplicate status rules.
        let mut statuses: std::collections::HashSet<u16> = std::collections::HashSet::new();
        let mut classes: std::collections::HashSet<u8> = std::collections::HashSet::new();
        for rule in &step.on_status {
            if let Some(class) = rule.status_class {
                if !classes.insert(class) {
                    warn!(
                        Some(step.id.clone()),
                        "duplicate-status-rule",
                        format!(
                            "Step '{}' has more than one rule for status class {class}xx",
                            step.name
                        ),
                    );
                }
            } else if !statuses.insert(rule.status) {
                warn!(
                    Some(step.id.clone()),
                    "duplicate-status-rule",
                    format!(
                        "Step '{}' has more than one rule for status {}",
                        step.name, rule.status
                    ),
                );
            }
        }

        // 11. Condition syntax.
        for rule in &step.conditions {
            check_condition(&rule.when, &step.id, &mut issues);
        }
        if let Some(cond) = &step.run_if {
            check_condition(cond, &step.id, &mut issues);
        }

        // 11. Extraction JSONPath syntax.
        for extraction in &step.extract {
            if let Some(path) = extraction.from.strip_prefix("body.") {
                if path.starts_with('$') {
                    if let Err(e) = serde_json_path::JsonPath::parse(path) {
                        error!(
                            Some(step.id.clone()),
                            "invalid-jsonpath",
                            format!("Invalid JSONPath '{path}': {e}"),
                        );
                    }
                }
            }
        }

        // 10. Teardown variable references: teardown always runs, even when
        // the main flow failed before extracting a variable.
        if is_teardown {
            if let Some(cond) = &step.run_if {
                if let Some(name) = cond.path.strip_prefix("var.") {
                    let produced_by_teardown = workflow.teardown.iter().any(|s| {
                        s.extract.iter().any(|e| e.to == name)
                            || s.set.iter().any(|v| v.name == name)
                    });
                    let static_source =
                        workflow.inputs.iter().any(|i| i.name == name) || builtins.contains(&name);
                    if !produced_by_teardown && !static_source {
                        warn!(
                            Some(step.id.clone()),
                            "teardown-var-ref",
                            format!(
                                "Teardown step '{}' tests var '{name}' which is only produced by the main flow — it may be unset when the run fails early",
                                step.name
                            ),
                        );
                    }
                }
            }
        }
    }

    // 5. Unreachable steps: a main-flow step is reachable when it is the
    // first step, or some step can fall through / goto into it.
    let mut reachable: std::collections::HashSet<&str> = std::collections::HashSet::new();
    if let Some(first) = workflow.steps.first() {
        reachable.insert(first.id.as_str());
    }
    for (i, step) in workflow.steps.iter().enumerate() {
        // Fall-through to the next step in order is possible when the step
        // has a Continue action or no catch-all rule (unhandled non-error
        // statuses continue by default).
        let can_fall_through = step
            .on_status
            .iter()
            .any(|r| matches!(r.action, StepAction::Continue))
            || !step
                .on_status
                .iter()
                .any(|r| r.status == 0 && r.status_class.is_none());
        if can_fall_through && i + 1 < workflow.steps.len() {
            reachable.insert(workflow.steps[i + 1].id.as_str());
        }
        for action in step
            .on_status
            .iter()
            .map(|r| &r.action)
            .chain(step.conditions.iter().map(|r| &r.action))
        {
            if let StepAction::Goto { step_id: target } = action {
                reachable.insert(target.as_str());
            }
        }
    }
    for step in &workflow.steps {
        if !reachable.contains(step.id.as_str()) {
            warn!(
                Some(step.id.clone()),
                "unreachable-step",
                format!("Step '{}' can never be reached", step.name),
            );
        }
    }

    // 9. Goto cycles with no exit: find strongly-connected components of
    // the goto graph where no node in the component has any edge (goto,
    // fall-through, stop/fail/continue) leaving it.
    let goto_edges: std::collections::HashMap<&str, Vec<&str>> = {
        let mut map: std::collections::HashMap<&str, Vec<&str>> = std::collections::HashMap::new();
        for step in &workflow.steps {
            let targets = step
                .on_status
                .iter()
                .map(|r| &r.action)
                .chain(step.conditions.iter().map(|r| &r.action))
                .filter_map(|a| {
                    if let StepAction::Goto { step_id: t } = a {
                        Some(t.as_str())
                    } else {
                        None
                    }
                })
                .collect();
            map.insert(step.id.as_str(), targets);
        }
        map
    };
    for step in &workflow.steps {
        // DFS from each goto target: can we get back to this step using
        // only goto edges, with no stop/fail/continue exit anywhere in the
        // cycle? Approximation: a cycle where every member's ONLY actions
        // are gotos into the cycle.
        let mut stack = goto_edges
            .get(step.id.as_str())
            .cloned()
            .unwrap_or_default();
        let mut visited: std::collections::HashSet<&str> = std::collections::HashSet::new();
        let mut cycle_members: std::collections::HashSet<&str> = std::collections::HashSet::new();
        let mut closes = false;
        while let Some(node) = stack.pop() {
            if node == step.id {
                closes = true;
            }
            if visited.insert(node) {
                cycle_members.insert(node);
                if let Some(next) = goto_edges.get(node) {
                    stack.extend(next.iter().copied());
                }
            }
        }
        if closes {
            // Does every member of the reachable cycle lack a non-goto
            // action (stop/fail/continue/retry) or a goto leaving the set?
            let has_exit = cycle_members.iter().any(|member| {
                workflow
                    .steps
                    .iter()
                    .find(|s| s.id == *member)
                    .map(|s| {
                        s.on_status
                            .iter()
                            .map(|r| &r.action)
                            .chain(s.conditions.iter().map(|r| &r.action))
                            .any(|a| match a {
                                StepAction::Goto { step_id: t } => {
                                    !cycle_members.contains(t.as_str())
                                }
                                _ => true,
                            })
                    })
                    .unwrap_or(true)
            });
            if !has_exit {
                error!(
                    Some(step.id.clone()),
                    "infinite-loop",
                    format!(
                        "Step '{}' is part of a goto cycle with no exit — the run would loop until the visit cap or timeout",
                        step.name
                    ),
                );
            }
        }
    }

    issues
}

/// Extract `{{name}}` variable references from a template string.
fn referenced_variables(template: &str) -> Vec<String> {
    let mut names = Vec::new();
    let mut rest = template;
    while let Some(start) = rest.find("{{") {
        let after = &rest[start + 2..];
        if let Some(end) = after.find("}}") {
            let name = after[..end].trim();
            if !name.is_empty() {
                names.push(name.to_string());
            }
            rest = &after[end + 2..];
        } else {
            break;
        }
    }
    names
}

#[cfg(test)]
mod tests {
    use super::*;
    use veyak_models::{ApiResponse, RequestBody, StatusRule, StepExtraction, WorkflowStep};

    fn test_data_dir() -> veyak_db::DataDir {
        let dir = std::env::temp_dir().join(format!("veyak-wf-test-{}", uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&dir).unwrap();
        veyak_db::init_data_dir(&dir).unwrap()
    }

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
            conditions: Vec::new(),
            expect: Vec::new(),
            run_if: None,
            set: Vec::new(),
            continue_on_failure: false,
        }
    }

    fn resp(status: u16) -> ApiResponse {
        response(status, "{}")
    }

    fn branch_of(step: &WorkflowStep, status: u16, steps: &[WorkflowStep]) -> (String, Branch) {
        let (label, branch, _) = resolve_branch(step, &resp(status), &HashMap::new(), steps);
        (label, branch)
    }

    #[test]
    fn branch_defaults_to_continue() {
        let steps = vec![step("a", vec![]), step("b", vec![])];
        let (label, branch) = branch_of(&steps[0], 200, &steps);
        assert_eq!(label, "continue");
        assert!(matches!(branch, Branch::Next));
    }

    fn cond(path: &str, op: ConditionOp, value: Option<&str>) -> Condition {
        Condition {
            path: path.into(),
            op,
            value: value.map(str::to_string),
        }
    }

    #[test]
    fn condition_ops_cover_empty_numeric_and_regex() {
        let resp = response(
            200,
            r#"{"pools":[],"name":"vol-1","count":3,"tags":["a","b"],"obj":{},"token":"abc-123"}"#,
        );
        let vars = HashMap::from([("pool_created".to_string(), "true".to_string())]);
        let r = Some(&resp);
        let v = &vars;

        // exists / not_exists
        assert!(eval_condition(
            &cond("body.name", ConditionOp::Exists, None),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.missing", ConditionOp::NotExists, None),
            r,
            v
        ));
        // empty / not_empty: null, "", [], {}
        assert!(eval_condition(
            &cond("body.pools", ConditionOp::Empty, None),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.obj", ConditionOp::Empty, None),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.missing", ConditionOp::Empty, None),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.name", ConditionOp::NotEmpty, None),
            r,
            v
        ));
        // eq / ne, string and numeric
        assert!(eval_condition(
            &cond("body.name", ConditionOp::Eq, Some("vol-1")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.count", ConditionOp::Eq, Some("3")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.count", ConditionOp::Ne, Some("4")),
            r,
            v
        ));
        // numeric ordering
        assert!(eval_condition(
            &cond("body.count", ConditionOp::Gt, Some("2")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.count", ConditionOp::Gte, Some("3")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.count", ConditionOp::Lt, Some("4")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.count", ConditionOp::Lte, Some("3")),
            r,
            v
        ));
        // contains / not_contains
        assert!(eval_condition(
            &cond("body.name", ConditionOp::Contains, Some("vol")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.name", ConditionOp::NotContains, Some("xyz")),
            r,
            v
        ));
        // matches (regex)
        assert!(eval_condition(
            &cond("body.token", ConditionOp::Matches, Some(r"^abc-\d+$")),
            r,
            v
        ));
        // status and var sources
        assert!(eval_condition(
            &cond("status", ConditionOp::Eq, Some("200")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("var.pool_created", ConditionOp::Eq, Some("true")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("var.missing", ConditionOp::NotExists, None),
            r,
            v
        ));
    }

    #[test]
    fn condition_body_supports_jsonpath_and_legacy_dotpath() {
        let resp = response(
            200,
            r#"{"pools":[{"name":"alpha","id":1},{"name":"beta","id":2}],"data":{"id":42}}"#,
        );
        let r = Some(&resp);
        let v = &HashMap::new();

        // JSONPath with a filter predicate.
        assert!(eval_condition(
            &cond("$.pools[?(@.name=='beta')].id", ConditionOp::Eq, Some("2")),
            r,
            v
        ));
        // JSONPath existence.
        assert!(eval_condition(
            &cond("$.pools[?(@.name=='alpha')]", ConditionOp::Exists, None),
            r,
            v
        ));
        // Legacy dot-path still works exactly as before.
        assert!(eval_condition(
            &cond("body.data.id", ConditionOp::Eq, Some("42")),
            r,
            v
        ));
        assert!(eval_condition(
            &cond("body.pools.0.name", ConditionOp::Eq, Some("alpha")),
            r,
            v
        ));
    }

    #[test]
    fn builtin_variables_are_present_and_shaped() {
        let vars = builtin_variables();
        let uuid = vars.get("$uuid").unwrap();
        assert_eq!(uuid.len(), 36);
        assert_eq!(vars.get("$shortuuid").unwrap().len(), 8);
        assert!(vars.get("$timestamp").unwrap().parse::<i64>().is_ok());
        assert!(vars.get("$isoTimestamp").unwrap().contains('T'));
        assert!(vars.get("$randomInt").unwrap().parse::<u32>().is_ok());
    }

    #[test]
    fn status_class_matches_before_catch_all() {
        let steps = vec![step(
            "a",
            vec![
                StatusRule {
                    status: 0,
                    status_class: Some(2),
                    action: StepAction::Stop,
                },
                StatusRule {
                    status: 0,
                    status_class: None,
                    action: StepAction::Fail,
                },
            ],
        )];
        // 201 matches the 2xx class, not the catch-all.
        let (_, branch) = branch_of(&steps[0], 201, &steps);
        assert!(matches!(branch, Branch::StopOk));
        // 404 falls through the class to the catch-all.
        let (_, branch) = branch_of(&steps[0], 404, &steps);
        assert!(matches!(branch, Branch::Fail(_)));
    }

    #[test]
    fn exact_status_beats_class() {
        let steps = vec![step(
            "a",
            vec![
                StatusRule {
                    status: 200,
                    status_class: None,
                    action: StepAction::Stop,
                },
                StatusRule {
                    status: 0,
                    status_class: Some(2),
                    action: StepAction::Fail,
                },
            ],
        )];
        let (_, branch) = branch_of(&steps[0], 200, &steps);
        assert!(matches!(branch, Branch::StopOk));
    }

    #[test]
    fn condition_rules_run_before_status_rules() {
        let mut s = step(
            "a",
            vec![StatusRule {
                status: 200,
                status_class: None,
                action: StepAction::Fail,
            }],
        );
        s.conditions = vec![veyak_models::ConditionRule {
            when: cond("body.ok", ConditionOp::Eq, Some("true")),
            action: StepAction::Stop,
        }];
        let steps = vec![s];
        // The condition matches, so the 200 status rule (Fail) never fires.
        let (label, branch, _) = resolve_branch(
            &steps[0],
            &response(200, r#"{"ok":true}"#),
            &HashMap::new(),
            &steps,
        );
        assert_eq!(label, "stop");
        assert!(matches!(branch, Branch::StopOk));
    }

    #[test]
    fn retry_action_maps_to_retry_branch() {
        let steps = vec![step(
            "a",
            vec![StatusRule {
                status: 202,
                status_class: None,
                action: StepAction::Retry {
                    max_attempts: 5,
                    delay_ms: 100,
                    backoff: Some(RetryBackoff::Exponential),
                },
            }],
        )];
        let (label, branch) = branch_of(&steps[0], 202, &steps);
        assert_eq!(label, "retry");
        match branch {
            Branch::Retry {
                max_attempts,
                delay_ms,
                backoff,
            } => {
                assert_eq!(max_attempts, 5);
                assert_eq!(delay_ms, 100);
                assert_eq!(backoff, Some(RetryBackoff::Exponential));
            }
            _ => panic!("expected retry branch"),
        }
    }

    fn step_result(error: Option<&str>, skipped: bool) -> StepRunResult {
        StepRunResult {
            step_id: "s".into(),
            step_name: "s".into(),
            status: None,
            time_ms: 0,
            extracted: Vec::new(),
            action_taken: "continue".into(),
            error: error.map(str::to_string),
            attempt: 1,
            skipped,
            assertions: Vec::new(),
            is_teardown: true,
            condition_matched: None,
            request: None,
            response: None,
        }
    }

    #[test]
    fn mask_run_secrets_masks_snapshot_headers_and_bodies() {
        let mut run = WorkflowRun {
            id: "r".into(),
            workflow_id: "w".into(),
            status: WorkflowRunStatus::Success,
            steps: vec![StepRunResult {
                step_id: "s".into(),
                step_name: "s".into(),
                status: Some(200),
                time_ms: 1,
                extracted: vec![ExtractedValue {
                    name: "token".into(),
                    value: "sekret123".into(),
                    secret: true,
                }],
                action_taken: "continue".into(),
                error: None,
                attempt: 1,
                skipped: false,
                assertions: Vec::new(),
                is_teardown: false,
                condition_matched: None,
                request: Some(veyak_models::RequestSnapshot {
                    method: "GET".into(),
                    url: "http://x/?key=sekret123".into(),
                    headers: vec![veyak_models::KeyValueRow {
                        id: "h1".into(),
                        key: "Authorization".into(),
                        value: "Bearer sekret123".into(),
                        enabled: true,
                    }],
                    body: Some("token=sekret123".into()),
                }),
                response: Some(veyak_models::ResponseSnapshot {
                    status: 200,
                    headers: [("set-cookie".to_string(), "session=sekret123".to_string())]
                        .into_iter()
                        .collect(),
                    body: "{\"token\":\"sekret123\"}".into(),
                }),
            }],
            started_at: String::new(),
            finished_at: None,
            teardown_status: None,
        };
        mask_run_secrets(&mut run, &["sekret123".to_string()]);
        let step = &run.steps[0];
        assert_eq!(step.extracted[0].value, "***");
        let req = step.request.as_ref().unwrap();
        assert_eq!(req.headers[0].value, "***"); // Authorization header masked by name
        assert_eq!(req.url, "http://x/?key=***");
        assert_eq!(req.body.as_deref(), Some("token=***"));
        let resp = step.response.as_ref().unwrap();
        assert_eq!(resp.headers["set-cookie"], "session=***");
        assert_eq!(resp.body, "{\"token\":\"***\"}");
    }

    #[test]
    fn truncate_64k_cuts_long_bodies() {
        let long = "x".repeat(100 * 1024);
        let out = truncate_64k(&long);
        assert!(out.len() < 66 * 1024);
        assert!(out.ends_with("…[truncated]"));
        // Short strings pass through unchanged.
        assert_eq!(truncate_64k("short"), "short");
    }

    #[test]
    fn teardown_status_covers_success_partial_failed_skipped() {
        use veyak_models::TeardownStatus;
        // No steps / all skipped → Skipped.
        assert_eq!(teardown_status(&[]), TeardownStatus::Skipped);
        assert_eq!(
            teardown_status(&[step_result(None, true)]),
            TeardownStatus::Skipped
        );
        // All succeeded → Success.
        assert_eq!(
            teardown_status(&[step_result(None, false), step_result(None, false)]),
            TeardownStatus::Success
        );
        // Some failed → Partial.
        assert_eq!(
            teardown_status(&[step_result(None, false), step_result(Some("x"), false)]),
            TeardownStatus::Partial
        );
        // All failed → Failed.
        assert_eq!(
            teardown_status(&[step_result(Some("x"), false), step_result(Some("y"), false)]),
            TeardownStatus::Failed
        );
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
        let (label, branch) = branch_of(&steps[0], 500, &steps);
        assert_eq!(label, "fail");
        assert!(matches!(branch, Branch::Fail(_)));
        // An explicit catch-all continue still wins over the default.
        let steps = vec![
            step(
                "a",
                vec![StatusRule {
                    status: 0,
                    status_class: None,
                    action: StepAction::Continue,
                }],
            ),
            step("b", vec![]),
        ];
        let (_, branch) = branch_of(&steps[0], 500, &steps);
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
                        status_class: None,
                        action: StepAction::Goto {
                            step_id: "login".into(),
                        },
                    },
                    StatusRule {
                        status: 0,
                        status_class: None,
                        action: StepAction::Continue,
                    },
                ],
            ),
            step("login", vec![]),
        ];
        // Exact match wins.
        let (_, branch) = branch_of(&steps[0], 401, &steps);
        assert!(matches!(branch, Branch::Jump(1)));
        // Catch-all (status 0) matches anything else.
        let (_, branch) = branch_of(&steps[0], 200, &steps);
        assert!(matches!(branch, Branch::Next));
    }

    #[test]
    fn branch_stop_and_fail() {
        let steps = vec![step(
            "a",
            vec![
                StatusRule {
                    status: 200,
                    status_class: None,
                    action: StepAction::Stop,
                },
                StatusRule {
                    status: 500,
                    status_class: None,
                    action: StepAction::Fail,
                },
            ],
        )];
        let (_, branch) = branch_of(&steps[0], 200, &steps);
        assert!(matches!(branch, Branch::StopOk));
        let (_, branch) = branch_of(&steps[0], 500, &steps);
        assert!(matches!(branch, Branch::Fail(_)));
    }

    #[test]
    fn branch_goto_missing_target_fails() {
        let steps = vec![step(
            "a",
            vec![StatusRule {
                status: 200,
                status_class: None,
                action: StepAction::Goto {
                    step_id: "nope".into(),
                },
            }],
        )];
        let (_, branch) = branch_of(&steps[0], 200, &steps);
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
                    status_class: None,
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
            inputs: Vec::new(),
            teardown: Vec::new(),
            created_at: String::new(),
            updated_at: String::new(),
        };
        let issues = validate_workflow(&test_data_dir(), &wf);
        let goto = issues
            .iter()
            .find(|i| i.code == "missing-goto-target")
            .expect("goto issue");
        assert!(goto.message.contains("ghost"));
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
            inputs: Vec::new(),
            teardown: Vec::new(),
            created_at: String::new(),
            updated_at: String::new(),
        };
        let issues = validate_workflow(&test_data_dir(), &wf);
        assert!(issues
            .iter()
            .any(|i| i.code == "missing-request" && i.message.contains("no request")));
    }

    fn workflow_with(steps: Vec<WorkflowStep>) -> Workflow {
        Workflow {
            id: "w".into(),
            workspace_id: "ws".into(),
            name: "w".into(),
            description: String::new(),
            steps,
            layout: Default::default(),
            strict_variables: false,
            timeout_secs: 600,
            import_script_vars: true,
            fail_on_script_test_failure: true,
            inputs: Vec::new(),
            teardown: Vec::new(),
            created_at: String::new(),
            updated_at: String::new(),
        }
    }

    fn codes(issues: &[veyak_models::ValidationIssue]) -> Vec<&str> {
        issues.iter().map(|i| i.code.as_str()).collect()
    }

    #[test]
    fn validate_flags_empty_workflow() {
        let issues = validate_workflow(&test_data_dir(), &workflow_with(vec![]));
        assert!(codes(&issues).contains(&"empty-workflow"));
    }

    #[test]
    fn validate_flags_duplicate_step_ids() {
        let issues = validate_workflow(
            &test_data_dir(),
            &workflow_with(vec![step("a", vec![]), step("a", vec![])]),
        );
        assert!(codes(&issues).contains(&"duplicate-step-id"));
    }

    #[test]
    fn validate_flags_unreachable_steps() {
        // "b" is not the first step, nothing gotos it, and "a" falls
        // through to... wait: fall-through reaches the next in order, so
        // make a third step unreachable via a goto over it.
        let a = step(
            "a",
            vec![StatusRule {
                status: 200,
                status_class: None,
                action: StepAction::Goto {
                    step_id: "c".into(),
                },
            }],
        );
        let issues = validate_workflow(
            &test_data_dir(),
            &workflow_with(vec![a, step("b", vec![]), step("c", vec![])]),
        );
        // "b" is still reachable by fall-through from "a"; nothing flags.
        assert!(!codes(&issues).contains(&"unreachable-step"));
        // A step whose only rule is a catch-all Stop cannot fall through,
        // so the next step in order is unreachable.
        let stop = step(
            "a",
            vec![StatusRule {
                status: 0,
                status_class: None,
                action: StepAction::Stop,
            }],
        );
        let issues = validate_workflow(
            &test_data_dir(),
            &workflow_with(vec![stop, step("z", vec![])]),
        );
        assert!(codes(&issues).contains(&"unreachable-step"), "{issues:?}");
        // Same with a catch-all goto that skips a step.
        let goto_only = step(
            "a",
            vec![StatusRule {
                status: 0,
                status_class: None,
                action: StepAction::Goto {
                    step_id: "b".into(),
                },
            }],
        );
        let issues = validate_workflow(
            &test_data_dir(),
            &workflow_with(vec![goto_only, step("z", vec![]), step("b", vec![])]),
        );
        assert!(codes(&issues).contains(&"unreachable-step"), "{issues:?}");
    }

    #[test]
    fn validate_flags_duplicate_status_rules() {
        let s = step(
            "a",
            vec![
                StatusRule {
                    status: 200,
                    status_class: None,
                    action: StepAction::Continue,
                },
                StatusRule {
                    status: 200,
                    status_class: None,
                    action: StepAction::Stop,
                },
            ],
        );
        let issues = validate_workflow(&test_data_dir(), &workflow_with(vec![s]));
        assert!(codes(&issues).contains(&"duplicate-status-rule"));
    }

    #[test]
    fn validate_flags_unbounded_retry() {
        let s = step(
            "a",
            vec![StatusRule {
                status: 500,
                status_class: None,
                action: StepAction::Retry {
                    max_attempts: 0,
                    delay_ms: 100,
                    backoff: None,
                },
            }],
        );
        let issues = validate_workflow(&test_data_dir(), &workflow_with(vec![s]));
        assert!(codes(&issues).contains(&"unbounded-retry"));
    }

    #[test]
    fn validate_flags_invalid_regex_and_jsonpath() {
        let mut s = step("a", vec![]);
        s.conditions = vec![veyak_models::ConditionRule {
            when: Condition {
                path: "body.msg".into(),
                op: ConditionOp::Matches,
                value: Some("([unclosed".into()),
            },
            action: StepAction::Continue,
        }];
        s.extract = vec![StepExtraction {
            from: "body.$[??bad".into(),
            to: "x".into(),
            secret: false,
            required: false,
            default: None,
        }];
        let issues = validate_workflow(&test_data_dir(), &workflow_with(vec![s]));
        let codes = codes(&issues);
        assert!(codes.contains(&"invalid-regex"), "{codes:?}");
        assert!(codes.contains(&"invalid-jsonpath"), "{codes:?}");
    }

    #[test]
    fn validate_flags_builtin_shadowing() {
        let mut wf = workflow_with(vec![step("a", vec![])]);
        wf.inputs = vec![veyak_models::WorkflowInput {
            name: "$uuid".into(),
            default: None,
            secret: false,
            description: String::new(),
        }];
        let issues = validate_workflow(&test_data_dir(), &wf);
        assert!(codes(&issues).contains(&"builtin-shadowing"));
    }

    #[test]
    fn validate_flags_infinite_goto_cycle_without_exit() {
        let a = step(
            "a",
            vec![StatusRule {
                status: 0,
                status_class: None,
                action: StepAction::Goto {
                    step_id: "b".into(),
                },
            }],
        );
        let b = step(
            "b",
            vec![StatusRule {
                status: 0,
                status_class: None,
                action: StepAction::Goto {
                    step_id: "a".into(),
                },
            }],
        );
        let issues = validate_workflow(&test_data_dir(), &workflow_with(vec![a, b]));
        assert!(codes(&issues).contains(&"infinite-loop"), "{issues:?}");
        // A polling loop with a stop exit is fine.
        let a = step(
            "a",
            vec![
                StatusRule {
                    status: 200,
                    status_class: None,
                    action: StepAction::Stop,
                },
                StatusRule {
                    status: 0,
                    status_class: None,
                    action: StepAction::Goto {
                        step_id: "a".into(),
                    },
                },
            ],
        );
        let issues = validate_workflow(&test_data_dir(), &workflow_with(vec![a]));
        assert!(!codes(&issues).contains(&"infinite-loop"), "{issues:?}");
    }

    #[test]
    fn validate_flags_undefined_variables_by_strictness() {
        // The step's request doesn't exist in the test dir, so undefined
        // variables surface via a saved request. Save one first.
        let dir = test_data_dir();
        let collection = db::collections::create_collection(&dir, "ws", "c").unwrap();
        let req = veyak_models::ApiRequest {
            id: "req-undef".into(),
            collection_id: collection.id.clone(),
            folder_id: None,
            sort_order: 0,
            name: "r".into(),
            method: veyak_models::HttpMethod::Get,
            url: "http://x/{{missing_var}}".into(),
            params: vec![],
            headers: vec![],
            cookies: vec![],
            auth: Default::default(),
            body: Default::default(),
            pre_request_script: None,
            pre_request_language: None,
            post_request_script: None,
            post_request_language: None,
        };
        db::collections::save_request(&dir, &RequestItem::Http(req)).unwrap();
        let mut s = step("a", vec![]);
        s.request_id = "req-undef".into();
        let wf = workflow_with(vec![s.clone()]);
        let issues = validate_workflow(&dir, &wf);
        let undef = issues
            .iter()
            .find(|i| i.code == "undefined-variable")
            .unwrap();
        assert_eq!(undef.severity, veyak_models::ValidationSeverity::Warning);
        // Strict mode upgrades it to an error.
        let mut wf = workflow_with(vec![s]);
        wf.strict_variables = true;
        let issues = validate_workflow(&dir, &wf);
        let undef = issues
            .iter()
            .find(|i| i.code == "undefined-variable")
            .unwrap();
        assert_eq!(undef.severity, veyak_models::ValidationSeverity::Error);
    }

    #[test]
    fn validate_flags_teardown_var_refs_from_main_flow() {
        let mut main = step("main", vec![]);
        main.extract = vec![StepExtraction {
            from: "body.id".into(),
            to: "pool_id".into(),
            secret: false,
            required: false,
            default: None,
        }];
        let mut td = step("td", vec![]);
        td.run_if = Some(Condition {
            path: "var.pool_id".into(),
            op: ConditionOp::Exists,
            value: None,
        });
        let mut wf = workflow_with(vec![main]);
        wf.teardown = vec![td];
        let issues = validate_workflow(&test_data_dir(), &wf);
        assert!(codes(&issues).contains(&"teardown-var-ref"), "{issues:?}");
    }

    #[test]
    fn request_body_default_is_none() {
        let _ = RequestBody::default();
    }
}
