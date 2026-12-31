//! Workflow persistence — one YAML file per workflow definition and per
//! recorded run, under the owning workspace's directory.
//!
//! Runs live at `workflow_runs/<workflow_id>/<run_id>.yaml`. Runs written
//! by older versions live flat at `workflow_runs/<run_id>.yaml` — both
//! layouts are read; no migration is required.

use veyak_db::{ensure_within_root, new_id, now_iso, read_yaml, validate_id, write_yaml, DataDir};
use veyak_error::{AppError, AppResult};
use veyak_models::{Workflow, WorkflowRun};

/// Default number of runs kept per workflow when settings don't say.
pub const DEFAULT_RUN_RETENTION: u32 = 50;

fn check_ids(dd: &DataDir, workspace_id: &str, workflow_id: &str) -> AppResult<()> {
    validate_id(workspace_id)?;
    validate_id(workflow_id)?;
    // Defense in depth: the joined path must stay under the data root.
    ensure_within_root(dd.root(), &dd.workflow_path(workspace_id, workflow_id))?;
    Ok(())
}

pub fn list_workflows(dd: &DataDir, workspace_id: &str) -> AppResult<Vec<Workflow>> {
    validate_id(workspace_id)?;
    let dir = dd.workflows_dir(workspace_id);
    if !dir.exists() {
        return Ok(Vec::new());
    }
    let mut out = Vec::new();
    for entry in std::fs::read_dir(&dir)? {
        let path = entry?.path();
        if path.extension().and_then(|e| e.to_str()) != Some("yaml") {
            continue;
        }
        // Tolerant listing: one corrupt file must not kill the whole list.
        match read_yaml::<Workflow>(&path) {
            Ok(w) => out.push(w),
            Err(e) => {
                log::warn!("skipping unparseable workflow file {}: {e}", path.display())
            }
        }
    }
    out.sort_by(|a, b| a.created_at.cmp(&b.created_at));
    Ok(out)
}

pub fn get_workflow(dd: &DataDir, workspace_id: &str, workflow_id: &str) -> AppResult<Workflow> {
    check_ids(dd, workspace_id, workflow_id)?;
    read_yaml(&dd.workflow_path(workspace_id, workflow_id))
}

/// Create or update a workflow (keyed by id). An empty id is generated
/// server-side; a non-empty id must pass [`validate_id`].
pub fn save_workflow(dd: &DataDir, mut workflow: Workflow) -> AppResult<Workflow> {
    validate_id(&workflow.workspace_id)?;
    if workflow.id.is_empty() {
        workflow.id = new_id();
        workflow.created_at = now_iso();
    } else {
        validate_id(&workflow.id)?;
    }
    ensure_within_root(
        dd.root(),
        &dd.workflow_path(&workflow.workspace_id, &workflow.id),
    )?;
    workflow.updated_at = now_iso();
    let dir = dd.workflows_dir(&workflow.workspace_id);
    std::fs::create_dir_all(&dir)?;
    write_yaml(
        &dd.workflow_path(&workflow.workspace_id, &workflow.id),
        &workflow,
    )?;
    Ok(workflow)
}

/// Delete a workflow and every recorded run for it.
pub fn delete_workflow(dd: &DataDir, workspace_id: &str, workflow_id: &str) -> AppResult<()> {
    check_ids(dd, workspace_id, workflow_id)?;
    let path = dd.workflow_path(workspace_id, workflow_id);
    if path.exists() {
        std::fs::remove_file(path)?;
    }
    // Cascade: the per-workflow run directory…
    let run_dir = dd.workflow_run_dir(workspace_id, workflow_id);
    if run_dir.exists() {
        std::fs::remove_dir_all(&run_dir)?;
    }
    // …and any legacy flat-layout runs for this workflow.
    let flat_dir = dd.workflow_runs_dir(workspace_id);
    if flat_dir.exists() {
        for entry in std::fs::read_dir(&flat_dir)? {
            let path = entry?.path();
            if path.extension().and_then(|e| e.to_str()) != Some("yaml") {
                continue;
            }
            if let Ok(run) = read_yaml::<WorkflowRun>(&path) {
                if run.workflow_id == workflow_id {
                    let _ = std::fs::remove_file(&path);
                }
            }
        }
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// Runs
// ---------------------------------------------------------------------------

pub fn save_run(dd: &DataDir, workspace_id: &str, run: &WorkflowRun) -> AppResult<()> {
    check_ids(dd, workspace_id, &run.workflow_id)?;
    validate_id(&run.id)?;
    let dir = dd.workflow_run_dir(workspace_id, &run.workflow_id);
    std::fs::create_dir_all(&dir)?;
    write_yaml(
        &dd.workflow_run_path(workspace_id, &run.workflow_id, &run.id),
        run,
    )?;
    Ok(())
}

/// Read one run by id, checking the per-workflow layout first and the
/// legacy flat layout second.
pub fn get_run(
    dd: &DataDir,
    workspace_id: &str,
    workflow_id: &str,
    run_id: &str,
) -> AppResult<WorkflowRun> {
    check_ids(dd, workspace_id, workflow_id)?;
    validate_id(run_id)?;
    let path = dd.workflow_run_path(workspace_id, workflow_id, run_id);
    if path.exists() {
        return read_yaml(&path);
    }
    let legacy = dd
        .workflow_runs_dir(workspace_id)
        .join(format!("{run_id}.yaml"));
    if legacy.exists() {
        let run: WorkflowRun = read_yaml(&legacy)?;
        if run.workflow_id == workflow_id {
            return Ok(run);
        }
    }
    Err(AppError::NotFound(format!("workflow run {run_id}")))
}

/// All runs for one workflow, newest first. Reads the per-workflow
/// directory and the legacy flat layout; unparseable files are skipped.
pub fn list_runs(
    dd: &DataDir,
    workspace_id: &str,
    workflow_id: &str,
) -> AppResult<Vec<WorkflowRun>> {
    check_ids(dd, workspace_id, workflow_id)?;
    let mut out = Vec::new();

    let dir = dd.workflow_run_dir(workspace_id, workflow_id);
    if dir.exists() {
        for entry in std::fs::read_dir(&dir)? {
            let path = entry?.path();
            if path.extension().and_then(|e| e.to_str()) != Some("yaml") {
                continue;
            }
            match read_yaml::<WorkflowRun>(&path) {
                Ok(run) => out.push(run),
                Err(e) => {
                    log::warn!("skipping unparseable run file {}: {e}", path.display())
                }
            }
        }
    }

    // Legacy flat layout: `workflow_runs/<run_id>.yaml`, filtered by owner.
    let flat_dir = dd.workflow_runs_dir(workspace_id);
    if flat_dir.exists() {
        for entry in std::fs::read_dir(&flat_dir)? {
            let path = entry?.path();
            if !path.is_file() || path.extension().and_then(|e| e.to_str()) != Some("yaml") {
                continue;
            }
            match read_yaml::<WorkflowRun>(&path) {
                Ok(run) if run.workflow_id == workflow_id => out.push(run),
                Ok(_) => {}
                Err(e) => {
                    log::warn!("skipping unparseable run file {}: {e}", path.display())
                }
            }
        }
    }

    out.sort_by(|a, b| b.started_at.cmp(&a.started_at)); // newest first
    Ok(out)
}

/// Keep only the newest `keep` runs per workflow; older files are deleted
/// from both the per-workflow directory and the legacy flat layout.
pub fn prune_runs(dd: &DataDir, workspace_id: &str, workflow_id: &str, keep: u32) -> AppResult<()> {
    let runs = list_runs(dd, workspace_id, workflow_id)?;
    if runs.len() <= keep as usize {
        return Ok(());
    }
    let keep_ids: std::collections::HashSet<&str> = runs
        .iter()
        .take(keep as usize)
        .map(|r| r.id.as_str())
        .collect();

    let dir = dd.workflow_run_dir(workspace_id, workflow_id);
    if dir.exists() {
        for entry in std::fs::read_dir(&dir)? {
            let path = entry?.path();
            if path.extension().and_then(|e| e.to_str()) != Some("yaml") {
                continue;
            }
            let id = path.file_stem().and_then(|s| s.to_str()).unwrap_or("");
            if !keep_ids.contains(id) {
                let _ = std::fs::remove_file(&path);
            }
        }
    }
    let flat_dir = dd.workflow_runs_dir(workspace_id);
    if flat_dir.exists() {
        for entry in std::fs::read_dir(&flat_dir)? {
            let path = entry?.path();
            if !path.is_file() || path.extension().and_then(|e| e.to_str()) != Some("yaml") {
                continue;
            }
            if let Ok(run) = read_yaml::<WorkflowRun>(&path) {
                if run.workflow_id == workflow_id && !keep_ids.contains(run.id.as_str()) {
                    let _ = std::fs::remove_file(&path);
                }
            }
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use veyak_models::WorkflowRunStatus;

    fn test_dir() -> DataDir {
        let dir = std::env::temp_dir().join(format!("veyak-wf-db-test-{}", uuid::Uuid::new_v4()));
        DataDir::at(dir)
    }

    fn workflow(id: &str) -> Workflow {
        Workflow {
            id: id.to_string(),
            workspace_id: "ws1".into(),
            name: "w".into(),
            description: String::new(),
            steps: Vec::new(),
            layout: Vec::new(),
            strict_variables: true,
            timeout_secs: 600,
            import_script_vars: true,
            fail_on_script_test_failure: true,
            inputs: Vec::new(),
            teardown: Vec::new(),
            created_at: now_iso(),
            updated_at: now_iso(),
        }
    }

    fn run(workflow_id: &str, run_id: &str, started_at: &str) -> WorkflowRun {
        WorkflowRun {
            id: run_id.into(),
            workflow_id: workflow_id.into(),
            status: WorkflowRunStatus::Success,
            steps: Vec::new(),
            started_at: started_at.into(),
            finished_at: None,
            teardown_status: None,
        }
    }

    #[test]
    fn rejects_traversal_ids_on_every_entry_point() {
        let dd = test_dir();
        let bad = ["../../x", "a/b", "a\\b", "..", &"x".repeat(129), "a\0b"];
        for id in bad {
            assert!(save_workflow(&dd, workflow(id)).is_err(), "save: {id:?}");
            assert!(get_workflow(&dd, "ws1", id).is_err(), "get: {id:?}");
            assert!(delete_workflow(&dd, "ws1", id).is_err(), "delete: {id:?}");
            assert!(list_runs(&dd, "ws1", id).is_err(), "list_runs: {id:?}");
            assert!(get_run(&dd, "ws1", "wf1", id).is_err(), "get_run: {id:?}");
        }
        // Empty ids fail everywhere except save (which generates one).
        for id in ["", "  "] {
            assert!(get_workflow(&dd, "ws1", id).is_err(), "get empty: {id:?}");
            assert!(delete_workflow(&dd, "ws1", id).is_err());
            assert!(list_runs(&dd, "ws1", id).is_err());
        }
        // Bad workspace ids too.
        assert!(list_workflows(&dd, "../x").is_err());
        assert!(get_workflow(&dd, "..", "wf1").is_err());
        assert!(save_workflow(&dd, {
            let mut w = workflow("wf1");
            w.workspace_id = "a/b".into();
            w
        })
        .is_err());
    }

    #[test]
    fn save_generates_id_when_empty() {
        let dd = test_dir();
        let saved = save_workflow(&dd, workflow("")).unwrap();
        assert!(!saved.id.is_empty());
        validate_id(&saved.id).unwrap();
        assert_eq!(get_workflow(&dd, "ws1", &saved.id).unwrap().name, "w");
    }

    #[test]
    fn listing_skips_corrupt_files() {
        let dd = test_dir();
        save_workflow(&dd, workflow("good")).unwrap();
        let dir = dd.workflows_dir("ws1");
        std::fs::write(dir.join("broken.yaml"), "{{{{not yaml").unwrap();
        let list = list_workflows(&dd, "ws1").unwrap();
        assert_eq!(list.len(), 1);
        assert_eq!(list[0].id, "good");
    }

    #[test]
    fn runs_use_per_workflow_dir_and_read_legacy_flat_layout() {
        let dd = test_dir();
        save_run(&dd, "ws1", &run("wf1", "r-new", "2026-01-02T00:00:00Z")).unwrap();
        assert!(dd.workflow_run_path("ws1", "wf1", "r-new").exists());

        // Legacy flat file written by an older version.
        let flat = dd.workflow_runs_dir("ws1");
        std::fs::create_dir_all(&flat).unwrap();
        write_yaml(
            &flat.join("r-old.yaml"),
            &run("wf1", "r-old", "2026-01-01T00:00:00Z"),
        )
        .unwrap();
        // A flat run belonging to a different workflow must not leak in.
        write_yaml(
            &flat.join("r-other.yaml"),
            &run("wf2", "r-other", "2026-01-03T00:00:00Z"),
        )
        .unwrap();

        let runs = list_runs(&dd, "ws1", "wf1").unwrap();
        let ids: Vec<&str> = runs.iter().map(|r| r.id.as_str()).collect();
        assert_eq!(ids, ["r-new", "r-old"]); // newest first
        assert_eq!(get_run(&dd, "ws1", "wf1", "r-old").unwrap().id, "r-old");
    }

    #[test]
    fn prune_keeps_newest_n() {
        let dd = test_dir();
        for i in 0..5 {
            save_run(
                &dd,
                "ws1",
                &run("wf1", &format!("r{i}"), &format!("2026-01-0{i}T00:00:00Z")),
            )
            .unwrap();
        }
        prune_runs(&dd, "ws1", "wf1", 2).unwrap();
        let runs = list_runs(&dd, "ws1", "wf1").unwrap();
        let ids: Vec<&str> = runs.iter().map(|r| r.id.as_str()).collect();
        assert_eq!(ids, ["r4", "r3"]);
    }

    #[test]
    fn delete_workflow_cascades_to_runs() {
        let dd = test_dir();
        save_workflow(&dd, workflow("wf1")).unwrap();
        save_run(&dd, "ws1", &run("wf1", "r1", "2026-01-01T00:00:00Z")).unwrap();
        let flat = dd.workflow_runs_dir("ws1");
        write_yaml(
            &flat.join("r0.yaml"),
            &run("wf1", "r0", "2025-12-31T00:00:00Z"),
        )
        .unwrap();

        delete_workflow(&dd, "ws1", "wf1").unwrap();
        assert!(!dd.workflow_path("ws1", "wf1").exists());
        assert!(!dd.workflow_run_dir("ws1", "wf1").exists());
        assert!(!flat.join("r0.yaml").exists());
    }
}
