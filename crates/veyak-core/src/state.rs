use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;

use tokio::sync::{mpsc, Mutex};
use tokio_tungstenite::tungstenite::Message;

use veyak_db::DataDir;
use veyak_error::AppResult;
use veyak_graphql::state::GraphQlState;
use veyak_grpc::state::GrpcState;
use veyak_models::PkceSession;

use crate::events::{CoreEvent, CoreEvents};
use crate::mcp::McpServerHandle;
use crate::oauth::OAuthServer;

/// Bundle identifier — must match `identifier` in `src-tauri/tauri.conf.json`
/// so the Flutter build reads and writes the exact same on-disk data.
pub const TAURI_IDENTIFIER: &str = "com.iamdhakrey.veyak";

/// In-memory map of active WebSocket connections, keyed by connection id.
pub type WsTx = mpsc::UnboundedSender<Message>;
pub type WsConnections = Arc<Mutex<HashMap<String, WsTx>>>;

/// Shared in-memory PKCE session for the in-flight login attempt.
pub type PkceSessionState = Arc<Mutex<Option<PkceSession>>>;

/// Frontend-agnostic application state.
///
/// Field-for-field compatible with the old Tauri `AppState`, plus the
/// in-memory PKCE session (previously a separately managed Tauri state) and
/// the [`CoreEvents`] bus replacing `AppHandle::emit`.
pub struct CoreState {
    pub data_dir: DataDir,
    pub ws_connections: WsConnections,
    pub grpc_state: GrpcState,
    pub graphql_state: GraphQlState,
    pub pkce_session: PkceSessionState,
    /// At most one OAuth loopback server at a time (single sign-in flow).
    pub oauth_server: Mutex<Option<OAuthServer>>,
    /// At most one embedded MCP HTTP server at a time (settings-toggled).
    pub mcp_server: Mutex<Option<McpServerHandle>>,
    pub events: CoreEvents,
    /// Active workflow runs, keyed by run id, for cancellation. Also used
    /// to prevent two concurrent runs of the same workflow.
    pub workflow_runs: WorkflowRunRegistry,
}

/// Registry of active workflow runs.
#[derive(Default)]
pub struct WorkflowRunRegistry {
    /// run id → cancel token.
    pub by_run_id:
        std::sync::Mutex<std::collections::HashMap<String, tokio_util::sync::CancellationToken>>,
    /// workflow id → run id (one active run per workflow).
    pub by_workflow_id: std::sync::Mutex<std::collections::HashMap<String, String>>,
}

impl WorkflowRunRegistry {
    /// Register a run. Returns the cancel token, or an error naming the
    /// running workflow when one is already active for it.
    pub fn register(
        &self,
        run_id: &str,
        workflow_id: &str,
    ) -> Result<tokio_util::sync::CancellationToken, String> {
        let mut by_wf = self.by_workflow_id.lock().unwrap();
        if let Some(existing) = by_wf.get(workflow_id) {
            return Err(format!(
                "Workflow is already running (run id {existing}) — cancel it first"
            ));
        }
        let token = tokio_util::sync::CancellationToken::new();
        by_wf.insert(workflow_id.to_string(), run_id.to_string());
        self.by_run_id
            .lock()
            .unwrap()
            .insert(run_id.to_string(), token.clone());
        Ok(token)
    }

    /// Cancel a run by id. Returns false when no such run is active.
    pub fn cancel(&self, run_id: &str) -> bool {
        if let Some(token) = self.by_run_id.lock().unwrap().get(run_id) {
            token.cancel();
            true
        } else {
            false
        }
    }

    /// Remove a run from the registry (on completion).
    pub fn unregister(&self, run_id: &str, workflow_id: &str) {
        self.by_run_id.lock().unwrap().remove(run_id);
        self.by_workflow_id.lock().unwrap().remove(workflow_id);
    }
}

impl CoreState {
    pub fn new(data_dir: DataDir) -> Self {
        Self {
            data_dir,
            ws_connections: Default::default(),
            grpc_state: Default::default(),
            graphql_state: Default::default(),
            pkce_session: Arc::new(Mutex::new(None)),
            oauth_server: Mutex::new(None),
            mcp_server: Mutex::new(None),
            events: CoreEvents::new(256),
            workflow_runs: Default::default(),
        }
    }

    /// Initialize the core for a concrete (already resolved) data directory.
    pub fn init_at(data_dir: PathBuf) -> AppResult<Self> {
        std::fs::create_dir_all(&data_dir)?;
        let data_dir = veyak_db::init_data_dir(&data_dir)?;
        Ok(Self::new(data_dir))
    }

    /// Initialize the core resolving the OS app-data dir for
    /// `com.iamdhakrey.veyak` — the exact same location the Tauri build
    /// resolves via `app.path().app_data_dir()`,
    /// so existing users keep their data.
    pub fn init_default() -> AppResult<Self> {
        // Tauri's `app_data_dir()` = BaseDirs::data_dir() joined with the
        // bundle identifier; `directories::ProjectDirs` uses a different
        // layout on Linux/macOS, so we join the identifier manually.
        let base = directories::BaseDirs::new().ok_or_else(|| {
            veyak_error::AppError::Other("could not resolve OS app data directory".into())
        })?;
        let data_dir = base.data_dir().join(TAURI_IDENTIFIER);
        Self::init_at(data_dir)
    }

    pub fn subscribe(&self) -> tokio::sync::broadcast::Receiver<CoreEvent> {
        self.events.subscribe()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn registry_prevents_concurrent_runs_of_same_workflow() {
        let reg = WorkflowRunRegistry::default();
        let _t1 = reg.register("run-1", "wf-1").unwrap();
        let err = reg.register("run-2", "wf-1").unwrap_err();
        assert!(err.contains("already running"), "unexpected: {err}");
        // A different workflow can run concurrently.
        assert!(reg.register("run-3", "wf-2").is_ok());
    }

    #[test]
    fn registry_unregister_allows_rerun() {
        let reg = WorkflowRunRegistry::default();
        reg.register("run-1", "wf-1").unwrap();
        reg.unregister("run-1", "wf-1");
        assert!(reg.register("run-2", "wf-1").is_ok());
    }

    #[test]
    fn registry_cancel_marks_token_and_reports_unknown() {
        let reg = WorkflowRunRegistry::default();
        let token = reg.register("run-1", "wf-1").unwrap();
        assert!(!token.is_cancelled());
        assert!(reg.cancel("run-1"));
        assert!(token.is_cancelled());
        // Unknown run id → false.
        assert!(!reg.cancel("nope"));
    }
}
