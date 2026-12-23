//! Workflow persistence — one YAML file per workflow definition and per
//! recorded run, under the owning workspace's directory.

use veyak_db::{new_id, now_iso, read_yaml, write_yaml, DataDir};
use veyak_error::AppResult;
use veyak_models::{Workflow, WorkflowRun};

pub fn list_workflows(dd: &DataDir, workspace_id: &str) -> AppResult<Vec<Workflow>> {
    let dir = dd.workflows_dir(workspace_id);
    if !dir.exists() {
        return Ok(Vec::new());
    }
    let mut out = Vec::new();
    for entry in std::fs::read_dir(&dir)? {
        let path = entry?.path();
        if path.extension().and_then(|e| e.to_str()) == Some("yaml") {
            out.push(read_yaml::<Workflow>(&path)?);
        }
    }
    out.sort_by(|a, b| a.created_at.cmp(&b.created_at));
    Ok(out)
}

pub fn get_workflow(dd: &DataDir, workspace_id: &str, workflow_id: &str) -> AppResult<Workflow> {
    read_yaml(&dd.workflow_path(workspace_id, workflow_id))
}

/// Create or update a workflow (keyed by id).
pub fn save_workflow(dd: &DataDir, mut workflow: Workflow) -> AppResult<Workflow> {
    if workflow.id.is_empty() {
        workflow.id = new_id();
        workflow.created_at = now_iso();
    }
    workflow.updated_at = now_iso();
    let dir = dd.workflows_dir(&workflow.workspace_id);
    std::fs::create_dir_all(&dir)?;
    write_yaml(
        &dd.workflow_path(&workflow.workspace_id, &workflow.id),
        &workflow,
    )?;
    Ok(workflow)
}

pub fn delete_workflow(dd: &DataDir, workspace_id: &str, workflow_id: &str) -> AppResult<()> {
    let path = dd.workflow_path(workspace_id, workflow_id);
    if path.exists() {
        std::fs::remove_file(path)?;
    }
    Ok(())
}

// ---------------------------------------------------------------------------
// Runs
// ---------------------------------------------------------------------------

pub fn save_run(dd: &DataDir, workspace_id: &str, run: &WorkflowRun) -> AppResult<()> {
    let dir = dd.workflow_runs_dir(workspace_id);
    std::fs::create_dir_all(&dir)?;
    write_yaml(&dd.workflow_run_path(workspace_id, &run.id), run)
}

pub fn list_runs(
    dd: &DataDir,
    workspace_id: &str,
    workflow_id: &str,
) -> AppResult<Vec<WorkflowRun>> {
    let dir = dd.workflow_runs_dir(workspace_id);
    if !dir.exists() {
        return Ok(Vec::new());
    }
    let mut out = Vec::new();
    for entry in std::fs::read_dir(&dir)? {
        let path = entry?.path();
        if path.extension().and_then(|e| e.to_str()) == Some("yaml") {
            let run = read_yaml::<WorkflowRun>(&path)?;
            if run.workflow_id == workflow_id {
                out.push(run);
            }
        }
    }
    out.sort_by(|a, b| b.started_at.cmp(&a.started_at)); // newest first
    Ok(out)
}
