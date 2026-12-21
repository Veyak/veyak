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
