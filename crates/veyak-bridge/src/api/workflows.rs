//! FRB-visible workflow commands — thin wrappers over
//! `veyak_core::commands::workflows`.

use veyak_models::{Workflow, WorkflowRun};

pub async fn list_workflows(workspaceid: String) -> Result<Vec<Workflow>, String> {
    veyak_core::commands::workflows::list_workflows(crate::core(), workspaceid)
        .await
        .map_err(|e| e.to_string())
}

pub async fn get_workflow(workspaceid: String, workflowid: String) -> Result<Workflow, String> {
    veyak_core::commands::workflows::get_workflow(crate::core(), workspaceid, workflowid)
        .await
        .map_err(|e| e.to_string())
}

pub async fn save_workflow(workflow: Workflow) -> Result<Workflow, String> {
    veyak_core::commands::workflows::save_workflow(crate::core(), workflow)
        .await
        .map_err(|e| e.to_string())
}

pub async fn delete_workflow(workspaceid: String, workflowid: String) -> Result<(), String> {
    veyak_core::commands::workflows::delete_workflow(crate::core(), workspaceid, workflowid)
        .await
        .map_err(|e| e.to_string())
}

pub async fn run_workflow(
    workspaceid: String,
    workflowid: String,
    inputs: std::collections::HashMap<String, String>,
) -> Result<WorkflowRun, String> {
    veyak_core::commands::workflows::run_workflow(crate::core(), workspaceid, workflowid, inputs)
        .await
        .map_err(|e| e.to_string())
}

pub async fn list_workflow_runs(
    workspaceid: String,
    workflowid: String,
) -> Result<Vec<WorkflowRun>, String> {
    veyak_core::commands::workflows::list_workflow_runs(crate::core(), workspaceid, workflowid)
        .await
        .map_err(|e| e.to_string())
}
