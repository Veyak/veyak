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

/// Run a workflow, streaming live progress events (RunStarted / StepStarted
/// / StepFinished / RunFinished) to `sink` as they happen. `RunFinished`
/// carries the final run record; when the run never starts (validation
/// errors, already running), a terminal `RunError` is emitted instead.
pub async fn run_workflow_stream(
    workspaceid: String,
    workflowid: String,
    inputs: std::collections::HashMap<String, String>,
    sink: crate::frb_generated::StreamSink<veyak_models::WorkflowRunEvent>,
) -> Result<(), String> {
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    let forward = tokio::spawn(async move {
        while let Some(event) = rx.recv().await {
            if sink.add(event).is_err() {
                break;
            }
        }
    });
    let result = veyak_core::workflow::run_workflow(
        crate::core(),
        &workspaceid,
        &workflowid,
        inputs,
        None,
        Some(tx.clone()),
    )
    .await;
    // The stream is the contract: surface start-up failures as a terminal
    // event so listeners aren't left hanging.
    if let Err(e) = &result {
        let _ = tx.send(veyak_models::WorkflowRunEvent::RunError {
            message: e.to_string(),
        });
    }
    drop(tx);
    let _ = forward.await;
    result.map(|_| ()).map_err(|e| e.to_string())
}

/// Cancel an active workflow run by run id.
pub async fn cancel_workflow_run(runid: String) -> Result<(), String> {
    veyak_core::commands::workflows::cancel_workflow_run(crate::core(), runid)
        .await
        .map_err(|e| e.to_string())
}

/// Validate a workflow definition without executing it.
pub async fn validate_workflow(
    workspaceid: String,
    workflowid: String,
) -> Result<Vec<veyak_models::ValidationIssue>, String> {
    veyak_core::commands::workflows::validate_workflow(crate::core(), workspaceid, workflowid)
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
