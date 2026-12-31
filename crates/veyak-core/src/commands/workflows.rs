//! Workflow commands — CRUD plus execution, shared by the bridge and MCP.

use veyak_error::AppResult;
use veyak_models::{Workflow, WorkflowRun};

use crate::db;
use crate::state::CoreState;
use crate::workflow;

pub async fn list_workflows(state: &CoreState, workspace_id: String) -> AppResult<Vec<Workflow>> {
    db::workflows::list_workflows(&state.data_dir, &workspace_id)
}

pub async fn get_workflow(
    state: &CoreState,
    workspace_id: String,
    workflow_id: String,
) -> AppResult<Workflow> {
    db::workflows::get_workflow(&state.data_dir, &workspace_id, &workflow_id)
}

pub async fn save_workflow(state: &CoreState, workflow: Workflow) -> AppResult<Workflow> {
    db::workflows::save_workflow(&state.data_dir, workflow)
}

pub async fn delete_workflow(
    state: &CoreState,
    workspace_id: String,
    workflow_id: String,
) -> AppResult<()> {
    db::workflows::delete_workflow(&state.data_dir, &workspace_id, &workflow_id)
}

pub async fn run_workflow(
    state: &CoreState,
    workspace_id: String,
    workflow_id: String,
    inputs: std::collections::HashMap<String, String>,
) -> AppResult<WorkflowRun> {
    workflow::run_workflow(state, &workspace_id, &workflow_id, inputs, None, None).await
}

/// Cancel an active workflow run by run id. Returns an error when no such
/// run is active (it may have already finished).
pub async fn cancel_workflow_run(state: &CoreState, run_id: String) -> AppResult<()> {
    if state.workflow_runs.cancel(&run_id) {
        Ok(())
    } else {
        Err(veyak_error::AppError::Invalid(format!(
            "No active workflow run with id '{run_id}'"
        )))
    }
}

/// Validate a workflow definition without executing it. Returns structured
/// issues; error-severity issues block runs.
pub async fn validate_workflow(
    state: &CoreState,
    workspace_id: String,
    workflow_id: String,
) -> AppResult<Vec<veyak_models::ValidationIssue>> {
    let workflow = db::workflows::get_workflow(&state.data_dir, &workspace_id, &workflow_id)?;
    Ok(workflow::validate_workflow(&state.data_dir, &workflow))
}

pub async fn list_workflow_runs(
    state: &CoreState,
    workspace_id: String,
    workflow_id: String,
) -> AppResult<Vec<WorkflowRun>> {
    db::workflows::list_runs(&state.data_dir, &workspace_id, &workflow_id)
}
