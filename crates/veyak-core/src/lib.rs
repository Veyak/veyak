//! # veyak-core
//!
//! The frontend-agnostic core of Veyak. Everything in here used to live
//! inside the Tauri shell (`src-tauri`); it now takes plain `&CoreState`
//! references and emits [`CoreEvent`]s on an in-process broadcast bus instead
//! of `AppHandle::emit`, so both the legacy Tauri shell and the new Flutter
//! frontend drive the exact same code.
//!
//! On-disk data layout is unchanged: [`CoreState::init_default`] resolves
//! the same `app_data_dir` the Tauri build used
//! (`$XDG_DATA_HOME/com.iamdhakrey.veyak` / `%APPDATA%/com.iamdhakrey.veyak`
//! / `~/Library/Application Support/com.iamdhakrey.veyak`).

// The MCP tool catalog is one large `serde_json::json!` literal; the default
// macro recursion limit (128) is not enough for it.
#![recursion_limit = "256"]

pub mod commands;
pub mod db;
pub mod deep_link;
pub mod events;
pub mod http;
pub mod mcp;
pub mod oauth;
#[cfg(not(target_os = "android"))]
pub mod scripting;
#[cfg(target_os = "android")]
#[path = "scripting_android.rs"]
pub mod scripting;
pub mod state;
pub mod workflow;
pub mod ws;

pub use events::{CoreEvent, CoreEvents};
pub use state::{CoreState, PkceSessionState, WsConnections, TAURI_IDENTIFIER};
pub use veyak_error::{AppError, AppResult};
