//! Backward-compatibility: workflow files written by older releases must
//! keep loading unchanged. The fixture is the v0.9.x format — no `layout`,
//! no `secret` on extractions, no conditions/assertions/inputs/teardown.

use veyak_models::{StepAction, Workflow};

const V1: &str = include_str!("fixtures/workflow_v1.yaml");

#[test]
fn old_format_workflow_loads_unchanged() {
    let wf: Workflow = serde_yaml::from_str(V1).expect("v1 workflow must parse");
    assert_eq!(wf.id, "wf-login-pool");
    assert_eq!(wf.workspace_id, "default-workspace");
    assert_eq!(wf.steps.len(), 2);

    // New fields fall back to defaults.
    assert!(wf.layout.is_empty());
    assert!(!wf.steps[0].extract[0].secret);

    // Status rules and actions survive intact.
    let rule = &wf.steps[1].on_status[0];
    assert_eq!(rule.status, 401);
    assert!(matches!(
        rule.action,
        StepAction::Goto { ref step_id } if step_id == "s1"
    ));
    assert!(matches!(
        wf.steps[1].on_status[1].action,
        StepAction::Continue
    ));
}

#[test]
fn old_format_workflow_round_trips_through_disk() {
    let dir = std::env::temp_dir().join(format!("veyak-compat-test-{}", uuid::Uuid::new_v4()));
    let dd = veyak_db::DataDir::at(dir);
    std::fs::create_dir_all(dd.workflows_dir("default-workspace")).unwrap();
    std::fs::write(dd.workflow_path("default-workspace", "wf-login-pool"), V1).unwrap();

    let loaded = veyak_core::db::workflows::get_workflow(&dd, "default-workspace", "wf-login-pool")
        .expect("old file loads through the db layer");
    assert_eq!(loaded.name, "Login then create pool");
    assert_eq!(loaded.steps.len(), 2);
}
