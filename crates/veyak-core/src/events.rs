//! Frontend-agnostic event bus.
//!
//! The Tauri shell subscribes to this bus and re-emits every event under the
//! exact same Tauri event name and JSON payload the React UI already listens
//! for. The Flutter app subscribes to the same bus through the FRB bridge as
//! a Dart `Stream`.

use serde::Serialize;
use tokio::sync::broadcast;

// Event names — identical to the historical Tauri event names so the React
// frontend works unchanged while both shells run on the same core.
pub const WS_MESSAGE: &str = "ws://message";
pub const WS_STATUS: &str = "ws://status";
pub const GRPC_MESSAGE: &str = "grpc://message";
pub const GRPC_METADATA: &str = "grpc://metadata";
pub const GRPC_STATUS: &str = "grpc://status";
pub const GRAPHQL_EVENT: &str = "graphql://event";
pub const OAUTH_REDIRECT_URI: &str = "redirect_uri";
pub const THEME_INSTALL_DEEP_LINK: &str = "deep-link://theme-install";

/// A single event emitted by the core towards whichever UI shell is attached.
#[derive(Clone, Debug, Serialize, serde::Deserialize)]
pub struct CoreEvent {
    /// Wire name, e.g. `"ws://message"`.
    pub name: String,
    /// Serialized payload, shape-compatible with the old typed Tauri emits.
    pub payload: serde_json::Value,
}

/// Clonable handle used by engines and commands to publish events.
#[derive(Clone)]
pub struct CoreEvents {
    tx: broadcast::Sender<CoreEvent>,
}

impl CoreEvents {
    pub fn new(capacity: usize) -> Self {
        let (tx, _) = broadcast::channel(capacity);
        Self { tx }
    }

    /// Publish an event. Serialization errors and a full/absent subscriber
    /// list are deliberately ignored — events are best-effort, exactly like
    /// `AppHandle::emit` error handling in the old Tauri shell.
    pub fn send<P: Serialize>(&self, name: impl Into<String>, payload: P) {
        match serde_json::to_value(payload) {
            Ok(value) => {
                let _ = self.tx.send(CoreEvent {
                    name: name.into(),
                    payload: value,
                });
            }
            Err(err) => {
                log::error!("failed to serialize core event payload: {err}");
            }
        }
    }

    /// Publish a pre-serialized JSON payload (for `serde_json::json!` sites).
    pub fn send_value(&self, name: impl Into<String>, payload: serde_json::Value) {
        let _ = self.tx.send(CoreEvent {
            name: name.into(),
            payload,
        });
    }

    pub fn subscribe(&self) -> broadcast::Receiver<CoreEvent> {
        self.tx.subscribe()
    }
}
