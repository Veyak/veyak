//! # veyak-mcp
//!
//! Standalone MCP (Model Context Protocol) server for Veyak, speaking
//! JSON-RPC 2.0 over stdio (newline-delimited JSON, per the MCP stdio
//! transport spec). All tool logic lives in `veyak_core::mcp` and is shared
//! with the in-app HTTP server — this binary is only the stdio transport,
//! provided by the official `rmcp` SDK (spec revision 2026-07-28, with
//! legacy initialize-handshake clients still served).
//!
//! It shares the app's on-disk data dir via [`CoreState::init_default`], so
//! every workspace, collection, request, environment and history entry the
//! desktop app manages is readable — and writable — by MCP clients such as
//! Claude Desktop, Cursor or opencode.
//!
//! Register it in an MCP client with:
//! ```json
//! { "mcpServers": { "veyak": { "command": "veyak-mcp" } } }
//! ```

use veyak_core::state::CoreState;

#[tokio::main]
async fn main() {
    // stdout is the protocol channel — all diagnostics go to stderr.
    let state = match CoreState::init_default() {
        Ok(s) => s,
        Err(e) => {
            eprintln!("[veyak-mcp] failed to init core state: {e}");
            std::process::exit(1);
        }
    };
    // The server runs for the process lifetime; leaking the state is the
    // simplest way to give the handler a 'static reference.
    let state: &'static CoreState = Box::leak(Box::new(state));

    if let Err(e) = veyak_core::mcp::serve_stdio(state).await {
        eprintln!("[veyak-mcp] {e}");
        std::process::exit(1);
    }
}
