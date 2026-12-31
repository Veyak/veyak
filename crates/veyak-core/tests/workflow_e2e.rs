//! End-to-end workflow tests against a local mock HTTP server on
//! 127.0.0.1: the acceptance scenario (login → check pool → create
//! pool/volume → poll → assert → always clean up) and its variants.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use axum::{
    extract::{Path, State},
    http::{StatusCode, Uri},
    response::IntoResponse,
    routing::{delete, get, post},
    Json, Router,
};
use serde_json::{json, Value};
use veyak_core::db;
use veyak_core::state::CoreState;
use veyak_models::{
    Assertion, Condition, ConditionOp, ConditionRule, RequestItem, StatusRule, StepAction,
    StepExtraction, StepRunResult, Workflow, WorkflowInput, WorkflowRunStatus, WorkflowStep,
};

// ---------------------------------------------------------------------------
// Mock server
// ---------------------------------------------------------------------------

#[derive(Default)]
struct MockState {
    pools: Vec<(String, String)>,  // (id, name)
    volumes: HashMap<String, u32>, // volume id → polls remaining until available
    deleted_volumes: Vec<String>,
    deleted_pools: Vec<String>,
    fail500_remaining: u32,
    next_id: u32,
}

impl MockState {
    fn id(&mut self, prefix: &str) -> String {
        self.next_id += 1;
        format!("{}-{}", prefix, self.next_id)
    }
}

type Shared = Arc<Mutex<MockState>>;

async fn login() -> impl IntoResponse {
    Json(json!({"token": "tok-abc-123"}))
}

async fn list_pools(State(state): State<Shared>, uri: Uri) -> impl IntoResponse {
    let state = state.lock().unwrap();
    let name = uri
        .query()
        .and_then(|q| {
            q.split('&')
                .find_map(|kv| kv.strip_prefix("name=").map(str::to_string))
        })
        .unwrap_or_default();
    let pools: Vec<Value> = state
        .pools
        .iter()
        .filter(|(_, n)| *n == name)
        .map(|(id, n)| json!({"id": id, "name": n}))
        .collect();
    Json(json!({"pools": pools}))
}

async fn create_pool(State(state): State<Shared>, Json(body): Json<Value>) -> impl IntoResponse {
    let mut state = state.lock().unwrap();
    let id = state.id("p");
    let name = body["name"].as_str().unwrap_or("unnamed").to_string();
    state.pools.push((id.clone(), name));
    (StatusCode::CREATED, Json(json!({"id": id})))
}

async fn create_volume(
    State(state): State<Shared>,
    Path(pool_id): Path<String>,
) -> impl IntoResponse {
    let mut state = state.lock().unwrap();
    if !state.pools.iter().any(|(id, _)| *id == pool_id) {
        return (StatusCode::NOT_FOUND, Json(json!({"error": "no pool"})));
    }
    let id = state.id("v");
    state.volumes.insert(id.clone(), 2); // two polls until available
    (
        StatusCode::ACCEPTED,
        Json(json!({"id": id, "status": "creating"})),
    )
}

async fn get_volume(State(state): State<Shared>, Path(id): Path<String>) -> impl IntoResponse {
    let mut state = state.lock().unwrap();
    match state.volumes.get_mut(&id) {
        Some(remaining) if *remaining > 0 => {
            *remaining -= 1;
            (
                StatusCode::ACCEPTED,
                Json(json!({"id": id, "status": "creating"})),
            )
        }
        Some(_) => (
            StatusCode::OK,
            Json(json!({"id": id, "status": "available"})),
        ),
        None => (StatusCode::NOT_FOUND, Json(json!({"error": "no volume"}))),
    }
}

async fn delete_volume(State(state): State<Shared>, Path(id): Path<String>) -> impl IntoResponse {
    let mut state = state.lock().unwrap();
    state.volumes.remove(&id);
    state.deleted_volumes.push(id);
    StatusCode::NO_CONTENT
}

async fn delete_pool(State(state): State<Shared>, Path(id): Path<String>) -> impl IntoResponse {
    let mut state = state.lock().unwrap();
    state.pools.retain(|(pid, _)| *pid != id);
    state.deleted_pools.push(id);
    StatusCode::NO_CONTENT
}

async fn flaky(State(state): State<Shared>) -> impl IntoResponse {
    let mut state = state.lock().unwrap();
    if state.fail500_remaining > 0 {
        state.fail500_remaining -= 1;
        (
            StatusCode::INTERNAL_SERVER_ERROR,
            Json(json!({"error": "boom"})),
        )
    } else {
        (StatusCode::OK, Json(json!({"ok": true})))
    }
}

async fn slow() -> impl IntoResponse {
    tokio::time::sleep(std::time::Duration::from_secs(30)).await;
    Json(json!({"ok": true}))
}

async fn spawn_mock() -> (Shared, String) {
    let state: Shared = Arc::new(Mutex::new(MockState::default()));
    let app = Router::new()
        .route("/login", post(login))
        .route("/pools", get(list_pools).post(create_pool))
        .route("/pools/{id}/volumes", post(create_volume))
        .route("/volumes/{id}", get(get_volume).delete(delete_volume))
        .route("/pools/{id}", delete(delete_pool))
        .route("/flaky", get(flaky))
        .route("/slow", get(slow))
        .with_state(state.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    tokio::spawn(async move {
        axum::serve(listener, app).await.unwrap();
    });
    (state, format!("http://{addr}"))
}

// ---------------------------------------------------------------------------
// Fixture helpers
// ---------------------------------------------------------------------------

fn test_state() -> Arc<CoreState> {
    let dir = std::env::temp_dir().join(format!("veyak-wf-e2e-{}", uuid::Uuid::new_v4()));
    Arc::new(CoreState::init_at(dir).expect("test state"))
}

fn as_http_mut(item: &mut RequestItem) -> &mut veyak_models::ApiRequest {
    match item {
        RequestItem::Http(r) => r,
        _ => panic!("expected HTTP request"),
    }
}

fn http_request(
    id: &str,
    collection_id: &str,
    method: veyak_models::HttpMethod,
    url: &str,
) -> RequestItem {
    RequestItem::Http(veyak_models::ApiRequest {
        id: id.into(),
        collection_id: collection_id.into(),
        folder_id: None,
        sort_order: 0,
        name: id.into(),
        method,
        url: url.into(),
        params: vec![],
        headers: vec![],
        cookies: vec![],
        auth: Default::default(),
        body: Default::default(),
        pre_request_script: None,
        pre_request_language: None,
        post_request_script: None,
        post_request_language: None,
    })
}

fn step(id: &str, request_id: &str) -> WorkflowStep {
    WorkflowStep {
        id: id.into(),
        name: id.into(),
        request_id: request_id.into(),
        extract: vec![],
        on_status: vec![],
        max_visits: None,
        timeout_ms: None,
        conditions: vec![],
        expect: vec![],
        run_if: None,
        set: vec![],
        continue_on_failure: false,
    }
}

fn extraction(from: &str, to: &str) -> StepExtraction {
    StepExtraction {
        from: from.into(),
        to: to.into(),
        secret: false,
        required: true,
        default: None,
    }
}

fn goto(target: &str) -> StepAction {
    StepAction::Goto {
        step_id: target.into(),
    }
}

fn status_rule(status: u16, action: StepAction) -> StatusRule {
    StatusRule {
        status,
        status_class: None,
        action,
    }
}

fn workflow(id: &str, workspace_id: &str, steps: Vec<WorkflowStep>) -> Workflow {
    Workflow {
        id: id.into(),
        workspace_id: workspace_id.into(),
        name: id.into(),
        description: String::new(),
        steps,
        layout: vec![],
        strict_variables: true,
        timeout_secs: 60,
        import_script_vars: true,
        fail_on_script_test_failure: true,
        inputs: vec![],
        teardown: vec![],
        created_at: String::new(),
        updated_at: String::new(),
    }
}

/// Build the full acceptance workflow against the mock server and persist
/// it (plus its requests) into the state's data dir. Returns the workspace
/// id.
fn setup_acceptance(state: &CoreState, base: &str) -> String {
    let ws = "default-workspace";
    let collection = db::collections::create_collection(&state.data_dir, ws, "e2e").unwrap();
    let col = collection.id;

    let mut login = http_request(
        "req-login",
        &col,
        veyak_models::HttpMethod::Post,
        &format!("{base}/login"),
    );
    as_http_mut(&mut login).body.raw = Some("{}".into());

    let mut check = http_request(
        "req-check",
        &col,
        veyak_models::HttpMethod::Get,
        &format!("{base}/pools?name={{{{pool_name}}}}"),
    );
    as_http_mut(&mut check).headers = vec![veyak_models::KeyValueRow {
        id: "h1".into(),
        key: "Authorization".into(),
        value: "Bearer {{token}}".into(),
        enabled: true,
    }];

    let mut create_pool = http_request(
        "req-create-pool",
        &col,
        veyak_models::HttpMethod::Post,
        &format!("{base}/pools"),
    );
    let p = as_http_mut(&mut create_pool);
    p.headers = vec![veyak_models::KeyValueRow {
        id: "h1".into(),
        key: "Content-Type".into(),
        value: "application/json".into(),
        enabled: true,
    }];
    p.body.raw = Some(r#"{"name":"{{pool_name}}"}"#.into());

    let create_vol = http_request(
        "req-create-vol",
        &col,
        veyak_models::HttpMethod::Post,
        &format!("{base}/pools/{{{{pool_id}}}}/volumes"),
    );
    let poll = http_request(
        "req-poll",
        &col,
        veyak_models::HttpMethod::Get,
        &format!("{base}/volumes/{{{{vol_id}}}}"),
    );
    let verify = http_request(
        "req-verify",
        &col,
        veyak_models::HttpMethod::Get,
        &format!("{base}/volumes/{{{{vol_id}}}}"),
    );
    let del_vol = http_request(
        "req-del-vol",
        &col,
        veyak_models::HttpMethod::Delete,
        &format!("{base}/volumes/{{{{vol_id}}}}"),
    );
    let del_pool = http_request(
        "req-del-pool",
        &col,
        veyak_models::HttpMethod::Delete,
        &format!("{base}/pools/{{{{pool_id}}}}"),
    );

    for req in [
        login,
        check,
        create_pool,
        create_vol,
        poll,
        verify,
        del_vol,
        del_pool,
    ] {
        db::collections::save_request(&state.data_dir, &req).unwrap();
    }

    // Steps.
    let mut s_login = step("login", "req-login");
    s_login.extract = vec![extraction("body.token", "token")];

    let mut s_check = step("check-pool", "req-check");
    s_check.conditions = vec![ConditionRule {
        when: Condition {
            path: "body.$.pools".into(),
            op: ConditionOp::Empty,
            value: None,
        },
        action: goto("create-pool"),
    }];
    // Pool exists → skip creation, straight to volume.
    s_check.on_status = vec![status_rule(200, goto("create-volume"))];

    let mut s_create_pool = step("create-pool", "req-create-pool");
    s_create_pool.extract = vec![extraction("body.id", "pool_id")];
    s_create_pool.set = vec![veyak_models::SetVariable {
        name: "pool_created".into(),
        value: "true".into(),
    }];
    s_create_pool.on_status = vec![status_rule(201, StepAction::Continue)];

    let mut s_create_vol = step("create-volume", "req-create-vol");
    s_create_vol.extract = vec![extraction("body.id", "vol_id")];
    s_create_vol.on_status = vec![status_rule(202, StepAction::Continue)];

    let mut s_poll = step("poll", "req-poll");
    s_poll.max_visits = Some(10);
    s_poll.on_status = vec![
        status_rule(202, goto("poll")),
        status_rule(200, StepAction::Continue),
    ];

    // Separate verify step: assertions run per visit, so the assert phase
    // gets its own step after the poll loop exits.
    let mut s_verify = step("verify", "req-verify");
    s_verify.expect = vec![
        Assertion {
            path: "status".into(),
            op: ConditionOp::Eq,
            value: Some("200".into()),
            message: Some("volume GET failed".into()),
        },
        Assertion {
            path: "body.status".into(),
            op: ConditionOp::Eq,
            value: Some("available".into()),
            message: Some("volume never became available".into()),
        },
    ];

    // Teardown: always delete the volume; delete the pool only when this
    // run created it.
    let mut t_vol = step("teardown-volume", "req-del-vol");
    t_vol.run_if = Some(Condition {
        path: "var.vol_id".into(),
        op: ConditionOp::Exists,
        value: None,
    });
    let mut t_pool = step("teardown-pool", "req-del-pool");
    t_pool.run_if = Some(Condition {
        path: "var.pool_created".into(),
        op: ConditionOp::Eq,
        value: Some("true".into()),
    });

    let mut wf = workflow(
        "wf-acceptance",
        ws,
        vec![
            s_login,
            s_check,
            s_create_pool,
            s_create_vol,
            s_poll,
            s_verify,
        ],
    );
    wf.inputs = vec![WorkflowInput {
        name: "pool_name".into(),
        default: Some("pool-{{$shortuuid}}".into()),
        secret: false,
        description: String::new(),
    }];
    wf.teardown = vec![t_vol, t_pool];
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();
    ws.to_string()
}

fn step_result<'a>(run: &'a veyak_models::WorkflowRun, id: &str) -> &'a StepRunResult {
    run.steps
        .iter()
        .find(|s| s.step_id == id)
        .unwrap_or_else(|| panic!("step {id} missing from run: {run:#?}"))
}

/// The LAST visit of a step (loops record one result per visit).
fn last_step_result<'a>(run: &'a veyak_models::WorkflowRun, id: &str) -> &'a StepRunResult {
    run.steps
        .iter()
        .rev()
        .find(|s| s.step_id == id)
        .unwrap_or_else(|| panic!("step {id} missing from run: {run:#?}"))
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

#[tokio::test]
async fn acceptance_happy_path_creates_and_cleans_up() {
    let (mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = setup_acceptance(&state, &base);

    let run = veyak_core::workflow::run_workflow(
        &state,
        &ws,
        "wf-acceptance",
        HashMap::new(),
        None,
        None,
    )
    .await
    .unwrap();

    assert_eq!(run.status, WorkflowRunStatus::Success, "{run:#?}");
    // Pool was missing → created → volume polled until available.
    assert_eq!(step_result(&run, "login").status, Some(200));
    assert_eq!(step_result(&run, "create-pool").status, Some(201));
    assert_eq!(step_result(&run, "create-volume").status, Some(202));
    assert_eq!(last_step_result(&run, "poll").status, Some(200));
    assert_eq!(step_result(&run, "verify").status, Some(200));
    // Token extracted but masked in the persisted run.
    let login_step = step_result(&run, "login");
    let token = login_step
        .extracted
        .iter()
        .find(|e| e.name == "token")
        .unwrap();
    assert_eq!(token.value, "***");
    assert!(token.secret);
    // Snapshots captured and masked.
    let check = step_result(&run, "check-pool");
    let req = check.request.as_ref().expect("request snapshot");
    assert_eq!(req.headers[0].value, "***"); // Authorization masked
                                             // Teardown ran: volume and pool both deleted.
    assert_eq!(
        run.teardown_status,
        Some(veyak_models::TeardownStatus::Success)
    );
    let mock = mock.lock().unwrap();
    assert_eq!(mock.deleted_volumes.len(), 1);
    assert_eq!(mock.deleted_pools.len(), 1);
    assert!(mock.pools.is_empty());
    assert!(mock.volumes.is_empty());
}

#[tokio::test]
async fn acceptance_existing_pool_skips_creation_and_keeps_it() {
    let (mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = setup_acceptance(&state, &base);

    // Pre-create the pool under a fixed name and pass it as an input.
    mock.lock()
        .unwrap()
        .pools
        .push(("p-existing".into(), "mine".into()));
    let inputs = HashMap::from([("pool_name".to_string(), "mine".to_string())]);
    let run = veyak_core::workflow::run_workflow(&state, &ws, "wf-acceptance", inputs, None, None)
        .await
        .unwrap();

    // create-pool skipped via the check-pool branch; pool_id never set, so
    // create-volume 404s... unless the check step extracted the id. It
    // doesn't — so this variant must fail at create-volume.
    // (This documents the fixture's behavior: pool-exists branching needs
    // an extraction on check-pool. See the next test for that variant.)
    assert_eq!(run.status, WorkflowRunStatus::Failed, "{run:#?}");
    // Teardown still ran; the pre-existing pool was NOT deleted.
    let mock = mock.lock().unwrap();
    assert!(mock.deleted_pools.is_empty());
    assert_eq!(mock.pools.len(), 1);
}

#[tokio::test]
async fn acceptance_existing_pool_full_path_with_extraction() {
    let (mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = setup_acceptance(&state, &base);

    // Extend check-pool to extract the existing pool's id.
    let mut wf = db::workflows::get_workflow(&state.data_dir, &ws, "wf-acceptance").unwrap();
    let check = wf.steps.iter_mut().find(|s| s.id == "check-pool").unwrap();
    check.extract = vec![StepExtraction {
        from: "body.$.pools[0].id".into(),
        to: "pool_id".into(),
        secret: false,
        required: false,
        default: None,
    }];
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    mock.lock()
        .unwrap()
        .pools
        .push(("p-existing".into(), "mine".into()));
    let inputs = HashMap::from([("pool_name".to_string(), "mine".to_string())]);
    let run = veyak_core::workflow::run_workflow(&state, &ws, "wf-acceptance", inputs, None, None)
        .await
        .unwrap();

    assert_eq!(run.status, WorkflowRunStatus::Success, "{run:#?}");
    let mock = mock.lock().unwrap();
    assert_eq!(mock.deleted_volumes.len(), 1);
    assert!(
        mock.deleted_pools.is_empty(),
        "pre-existing pool must survive"
    );
    assert_eq!(mock.pools.len(), 1);
}

#[tokio::test]
async fn failing_assertion_fails_run_but_teardown_still_runs() {
    let (mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = setup_acceptance(&state, &base);

    // Break the verify assertion: require status 201.
    let mut wf = db::workflows::get_workflow(&state.data_dir, &ws, "wf-acceptance").unwrap();
    let verify = wf.steps.iter_mut().find(|s| s.id == "verify").unwrap();
    verify.expect = vec![Assertion {
        path: "status".into(),
        op: ConditionOp::Eq,
        value: Some("201".into()),
        message: Some("forced failure".into()),
    }];
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    let run = veyak_core::workflow::run_workflow(
        &state,
        &ws,
        "wf-acceptance",
        HashMap::new(),
        None,
        None,
    )
    .await
    .unwrap();

    assert_eq!(run.status, WorkflowRunStatus::Failed, "{run:#?}");
    let verify = step_result(&run, "verify");
    assert!(!verify.assertions.is_empty());
    assert!(!verify.assertions[0].passed);
    // Teardown still cleaned up.
    let mock = mock.lock().unwrap();
    assert_eq!(mock.deleted_volumes.len(), 1);
    assert_eq!(mock.deleted_pools.len(), 1);
}

#[tokio::test]
async fn cancel_aborts_in_flight_request_and_runs_teardown() {
    let (_mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = "default-workspace";
    let collection = db::collections::create_collection(&state.data_dir, ws, "e2e").unwrap();
    let slow = http_request(
        "req-slow",
        &collection.id,
        veyak_models::HttpMethod::Get,
        &format!("{base}/slow"),
    );
    db::collections::save_request(&state.data_dir, &slow).unwrap();
    let wf = workflow("wf-slow", ws, vec![step("slow", "req-slow")]);
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    // Start the run, wait for it to register, then cancel.
    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    let handle = {
        let state = state.clone();
        tokio::spawn(async move {
            veyak_core::workflow::run_workflow(
                &state,
                ws,
                "wf-slow",
                HashMap::new(),
                None,
                Some(tx),
            )
            .await
        })
    };
    // Wait for RunStarted so the run is registered.
    let mut run_id = None;
    while let Some(event) = rx.recv().await {
        if let veyak_models::WorkflowRunEvent::RunStarted { run_id: id } = event {
            run_id = Some(id);
            break;
        }
    }
    let run_id = run_id.expect("run started");
    assert!(state.workflow_runs.cancel(&run_id));

    let run = handle.await.unwrap().unwrap();
    assert_eq!(run.status, WorkflowRunStatus::Cancelled, "{run:#?}");
    // Registry cleaned up after completion.
    assert!(!state.workflow_runs.cancel(&run_id));
}

#[tokio::test]
async fn concurrent_runs_of_same_workflow_are_rejected() {
    let (_mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = "default-workspace";
    let collection = db::collections::create_collection(&state.data_dir, ws, "e2e").unwrap();
    let slow = http_request(
        "req-slow",
        &collection.id,
        veyak_models::HttpMethod::Get,
        &format!("{base}/slow"),
    );
    db::collections::save_request(&state.data_dir, &slow).unwrap();
    let wf = workflow("wf-slow", ws, vec![step("slow", "req-slow")]);
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    let first = {
        let state = state.clone();
        tokio::spawn(async move {
            veyak_core::workflow::run_workflow(
                &state,
                ws,
                "wf-slow",
                HashMap::new(),
                None,
                Some(tx),
            )
            .await
        })
    };
    // Wait for the first run to start.
    while let Some(event) = rx.recv().await {
        if matches!(event, veyak_models::WorkflowRunEvent::RunStarted { .. }) {
            break;
        }
    }
    let second =
        veyak_core::workflow::run_workflow(&state, ws, "wf-slow", HashMap::new(), None, None).await;
    let err = second.unwrap_err().to_string();
    assert!(err.contains("already running"), "{err}");

    // Clean up: cancel the first run.
    let run_id = state
        .workflow_runs
        .by_workflow_id
        .lock()
        .unwrap()
        .get("wf-slow")
        .cloned();
    if let Some(id) = run_id {
        state.workflow_runs.cancel(&id);
    }
    let _ = first.await;
}

#[tokio::test]
async fn retry_recovers_from_flaky_500s() {
    let (mock, base) = spawn_mock().await;
    mock.lock().unwrap().fail500_remaining = 2;
    let state = test_state();
    let ws = "default-workspace";
    let collection = db::collections::create_collection(&state.data_dir, ws, "e2e").unwrap();
    let flaky = http_request(
        "req-flaky",
        &collection.id,
        veyak_models::HttpMethod::Get,
        &format!("{base}/flaky"),
    );
    db::collections::save_request(&state.data_dir, &flaky).unwrap();

    let mut s = step("flaky", "req-flaky");
    s.on_status = vec![
        status_rule(200, StepAction::Continue),
        status_rule(
            500,
            StepAction::Retry {
                max_attempts: 5,
                delay_ms: 10,
                backoff: None,
            },
        ),
    ];
    let wf = workflow("wf-flaky", ws, vec![s]);
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    let run =
        veyak_core::workflow::run_workflow(&state, ws, "wf-flaky", HashMap::new(), None, None)
            .await
            .unwrap();
    assert_eq!(run.status, WorkflowRunStatus::Success, "{run:#?}");
    // Two 500 attempts + the final 200.
    let attempts: Vec<&StepRunResult> = run.steps.iter().filter(|s| s.step_id == "flaky").collect();
    assert_eq!(attempts.len(), 3);
    assert_eq!(attempts[0].status, Some(500));
    assert_eq!(attempts[2].status, Some(200));
}

#[tokio::test]
async fn strict_variables_fail_before_sending() {
    let (_mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = "default-workspace";
    let collection = db::collections::create_collection(&state.data_dir, ws, "e2e").unwrap();
    let req = http_request(
        "req-undef",
        &collection.id,
        veyak_models::HttpMethod::Get,
        &format!("{base}/{{{{never_defined}}}}"),
    );
    db::collections::save_request(&state.data_dir, &req).unwrap();
    let wf = workflow("wf-undef", ws, vec![step("s", "req-undef")]);
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    // Strict mode: validation blocks the run entirely.
    let err =
        veyak_core::workflow::run_workflow(&state, ws, "wf-undef", HashMap::new(), None, None)
            .await
            .unwrap_err();
    assert!(err.to_string().contains("never_defined"), "{err}");
}

#[tokio::test]
async fn required_extraction_missing_fails_step() {
    let (_mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = "default-workspace";
    let collection = db::collections::create_collection(&state.data_dir, ws, "e2e").unwrap();
    let login = http_request(
        "req-login",
        &collection.id,
        veyak_models::HttpMethod::Post,
        &format!("{base}/login"),
    );
    db::collections::save_request(&state.data_dir, &login).unwrap();

    let mut s = step("login", "req-login");
    s.extract = vec![extraction("body.nonexistent", "nope")];
    let wf = workflow("wf-extract", ws, vec![s]);
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    let run =
        veyak_core::workflow::run_workflow(&state, ws, "wf-extract", HashMap::new(), None, None)
            .await
            .unwrap();
    assert_eq!(run.status, WorkflowRunStatus::Failed);
    assert!(step_result(&run, "login")
        .error
        .as_ref()
        .unwrap()
        .contains("nonexistent"));
}

#[tokio::test]
async fn live_progress_events_stream_in_order() {
    let (_mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = setup_acceptance(&state, &base);

    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    let run = veyak_core::workflow::run_workflow(
        &state,
        &ws,
        "wf-acceptance",
        HashMap::new(),
        None,
        Some(tx),
    )
    .await
    .unwrap();
    assert_eq!(run.status, WorkflowRunStatus::Success);

    let mut events = Vec::new();
    while let Ok(event) = rx.try_recv() {
        events.push(event);
    }
    assert!(matches!(
        events.first(),
        Some(veyak_models::WorkflowRunEvent::RunStarted { .. })
    ));
    assert!(matches!(
        events.last(),
        Some(veyak_models::WorkflowRunEvent::RunFinished { .. })
    ));
    let started = events
        .iter()
        .filter(|e| matches!(e, veyak_models::WorkflowRunEvent::StepStarted { .. }))
        .count();
    let finished = events
        .iter()
        .filter(|e| matches!(e, veyak_models::WorkflowRunEvent::StepFinished { .. }))
        .count();
    // 6 main steps (poll runs 3×, rest once) + 2 teardown steps.
    assert_eq!(started, 10, "{events:?}");
    assert_eq!(finished, started);
}

#[tokio::test]
async fn live_progress_events_never_leak_secrets() {
    let (mock, base) = spawn_mock().await;
    let state = test_state();
    let ws = setup_acceptance(&state, &base);

    let (tx, mut rx) = tokio::sync::mpsc::unbounded_channel();
    let run = veyak_core::workflow::run_workflow(
        &state,
        &ws,
        "wf-acceptance",
        HashMap::new(),
        None,
        Some(tx),
    )
    .await
    .unwrap();
    assert_eq!(run.status, WorkflowRunStatus::Success);
    drop(rx.recv().await); // channel closed; drain below

    // Serialize every event; the real token must appear nowhere.
    let mut all = String::new();
    while let Ok(event) = rx.try_recv() {
        all.push_str(&serde_json::to_string(&event).unwrap());
    }
    assert!(
        !all.contains("tok-abc-123"),
        "secret leaked in events: {all}"
    );
    let mock = mock.lock().unwrap();
    assert_eq!(mock.deleted_pools.len(), 1);
}

#[tokio::test]
async fn invalid_workflow_is_blocked_before_running() {
    let state = test_state();
    let ws = "default-workspace";
    // A workflow with a goto to a missing step: error-severity.
    let mut s = step("a", "req-missing");
    s.on_status = vec![status_rule(200, goto("ghost"))];
    let wf = workflow("wf-bad", ws, vec![s]);
    db::workflows::save_workflow(&state.data_dir, wf).unwrap();

    let err = veyak_core::workflow::run_workflow(&state, ws, "wf-bad", HashMap::new(), None, None)
        .await
        .unwrap_err();
    let msg = err.to_string();
    assert!(msg.contains("Workflow is invalid"), "{msg}");
    assert!(msg.contains("ghost"), "{msg}");
}
