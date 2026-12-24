//! FRB-visible API surface of the Veyak core.
//!
//! - `commands.rs` — generated 1:1 wrappers over every `veyak-core` command
//! - `init.rs` — process bootstrap (`coreInit`)
//! - `events.rs` — core event bus exposed as a Dart `Stream`
//! - `oauth.rs` — OAuth loopback server lifecycle
//! - `deep_link.rs` — `veyak://` theme-install link parsing

pub mod commands;
pub mod deep_link;
pub mod dto;
pub mod dto_commands;
pub mod events;
pub mod init;
pub mod models;
pub mod oauth;
pub mod workflows;
