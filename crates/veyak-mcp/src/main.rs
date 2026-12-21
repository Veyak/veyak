//! # veyak-mcp
//!
//! Standalone MCP (Model Context Protocol) server for Veyak, speaking
//! JSON-RPC 2.0 over stdio (newline-delimited JSON, per the MCP stdio
//! transport spec). All tool logic lives in `veyak_core::mcp` and is shared
//! with the in-app HTTP server — this binary is only the stdio transport.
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

use serde_json::{json, Value};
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

    let stdin = std::io::stdin();
    let mut line = String::new();

    loop {
        line.clear();
        let read = match stdin.read_line(&mut line) {
            Ok(n) => n,
            Err(e) => {
                eprintln!("[veyak-mcp] stdin read error: {e}");
                break;
            }
        };
        if read == 0 {
            break; // EOF — client closed the pipe
        }
        let trimmed = line.trim();
        if trimmed.is_empty() {
            continue;
        }

        let msg: Value = match serde_json::from_str(trimmed) {
            Ok(v) => v,
            Err(e) => {
                write_message(json!({
                    "jsonrpc": "2.0",
                    "id": Value::Null,
                    "error": {"code": -32700, "message": format!("Parse error: {e}")},
                }));
                continue;
            }
        };

        if let Some(response) = veyak_core::mcp::handle_message(&state, msg).await {
            write_message(response);
        }
    }
}

fn write_message(value: Value) {
    use std::io::Write;
    let mut out = std::io::stdout().lock();
    let _ = out.write_all(value.to_string().as_bytes());
    let _ = out.write_all(b"\n");
    let _ = out.flush();
}
