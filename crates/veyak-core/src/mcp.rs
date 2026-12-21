//! Embedded MCP (Model Context Protocol) server.
//!
//! Exposes the app's workspaces, collections, requests, environments and
//! history to MCP clients (Claude Desktop, Cursor, opencode, …). The same
//! tool logic backs two transports:
//!
//! - the standalone `veyak-mcp` binary (stdio transport), and
//! - this in-app HTTP server (MCP "streamable HTTP" transport), toggled from
//!   the app's settings — no separate install needed.
//!
//! The HTTP server binds loopback only (`127.0.0.1`) and answers:
//! - `POST /mcp`     — JSON-RPC 2.0 (initialize / ping / tools/list / tools/call)
//! - `GET  /health`  — liveness probe for the settings UI
//! - everything else — 404 / 405

use serde_json::{json, Value};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use tokio::sync::{oneshot, Mutex};
use tokio::task::JoinHandle;

use veyak_models::{AppSettings, RequestItem};

use crate::commands::{collections, environments, history, workspaces};
use crate::http;
use crate::state::CoreState;

pub const MCP_PROTOCOL_VERSION: &str = "2024-11-05";
pub const MCP_SERVER_NAME: &str = "veyak";
pub const DEFAULT_MCP_PORT: u32 = 7331;

// ---------------------------------------------------------------------------
// Server lifecycle
// ---------------------------------------------------------------------------

/// Handle for a running MCP HTTP server.
pub struct McpServerHandle {
    pub port: u32,
    shutdown: oneshot::Sender<()>,
    task: JoinHandle<()>,
}

impl McpServerHandle {
    pub async fn stop(self) {
        let _ = self.shutdown.send(());
        let _ = self.task.await;
    }
}

/// Start the server if the settings enable it; stop it otherwise. Restarts
/// when the port changed.
///
/// Takes `&'static CoreState` because the accept loop is a spawned task that
/// outlives the call — the bridge holds the core in a `static OnceLock`, so
/// callers there can provide this safely.
pub async fn sync_with_settings(state: &'static CoreState, settings: &AppSettings) {
    let mut guard = state.mcp_server.lock().await;
    let running_port = guard.as_ref().map(|h| h.port);

    match (settings.mcp.enabled, running_port) {
        (true, Some(p)) if p == settings.mcp.port => {} // already running
        (true, _) => {
            if let Some(handle) = guard.take() {
                handle.stop().await;
            }
            match start(state, settings.mcp.port).await {
                Ok(handle) => *guard = Some(handle),
                Err(e) => log::error!("MCP server failed to start: {e}"),
            }
        }
        (false, Some(_)) => {
            if let Some(handle) = guard.take() {
                handle.stop().await;
            }
        }
        (false, None) => {}
    }
}

async fn start(state: &'static CoreState, port: u32) -> Result<McpServerHandle, String> {
    let listener = TcpListener::bind((std::net::Ipv4Addr::LOCALHOST, port as u16))
        .await
        .map_err(|e| format!("cannot bind 127.0.0.1:{port}: {e}"))?;

    let (shutdown_tx, mut shutdown_rx) = oneshot::channel::<()>();

    let task = tokio::spawn(async move {
        loop {
            tokio::select! {
                _ = &mut shutdown_rx => break,
                accepted = listener.accept() => {
                    match accepted {
                        Ok((stream, _)) => {
                            tokio::spawn(handle_connection(state, stream));
                        }
                        Err(_) => break,
                    }
                }
            }
        }
    });

    log::info!("MCP server listening on http://127.0.0.1:{port}/mcp");
    Ok(McpServerHandle {
        port,
        shutdown: shutdown_tx,
        task,
    })
}

// ---------------------------------------------------------------------------
// Minimal HTTP/1.1 handling
// ---------------------------------------------------------------------------

async fn handle_connection(state: &'static CoreState, mut stream: tokio::net::TcpStream) {
    let mut buf = Vec::with_capacity(4096);
    let mut chunk = [0u8; 8192];

    // Read until end of headers.
    let header_end = loop {
        match stream.read(&mut chunk).await {
            Ok(0) => return,
            Ok(n) => {
                buf.extend_from_slice(&chunk[..n]);
                if let Some(pos) = find_subslice(&buf, b"\r\n\r\n") {
                    break pos + 4;
                }
                if buf.len() > 64 * 1024 {
                    return; // headers too large — bail
                }
            }
            Err(_) => return,
        }
    };

    let head = String::from_utf8_lossy(&buf[..header_end]).to_string();
    let mut lines = head.lines();
    let request_line = lines.next().unwrap_or("");
    let mut parts = request_line.split_whitespace();
    let method = parts.next().unwrap_or("");
    let path = parts.next().unwrap_or("");

    let mut content_length = 0usize;
    for line in lines {
        if let Some((name, value)) = line.split_once(':') {
            if name.trim().eq_ignore_ascii_case("content-length") {
                content_length = value.trim().parse().unwrap_or(0);
            }
        }
    }

    // Read the remaining body bytes.
    let mut body = buf[header_end..].to_vec();
    while body.len() < content_length {
        match stream.read(&mut chunk).await {
            Ok(0) => break,
            Ok(n) => body.extend_from_slice(&chunk[..n]),
            Err(_) => return,
        }
    }
    body.truncate(content_length);

    let (status, content_type, payload) = route(state, method, path, &body).await;
    let response = format!(
        "HTTP/1.1 {status}\r\nContent-Type: {content_type}\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
        payload.len()
    );
    let _ = stream.write_all(response.as_bytes()).await;
    let _ = stream.write_all(&payload).await;
    let _ = stream.shutdown().await;
}

async fn route(
    state: &'static CoreState,
    method: &str,
    path: &str,
    body: &[u8],
) -> (&'static str, &'static str, Vec<u8>) {
    match (method, path) {
        ("GET", "/health") => (
            "200 OK",
            "application/json",
            json!({"status": "ok", "name": MCP_SERVER_NAME}).to_string().into_bytes(),
        ),
        ("POST", "/mcp") => {
            let msg: Value = match serde_json::from_slice(body) {
                Ok(v) => v,
                Err(e) => {
                    let err = json!({
                        "jsonrpc": "2.0", "id": Value::Null,
                        "error": {"code": -32700, "message": format!("Parse error: {e}")},
                    });
                    return ("200 OK", "application/json", err.to_string().into_bytes());
                }
            };
            match handle_message(state, msg).await {
                Some(resp) => ("200 OK", "application/json", resp.to_string().into_bytes()),
                // Notification — nothing to return.
                None => ("202 Accepted", "text/plain", Vec::new()),
            }
        }
        ("GET", "/mcp") | ("DELETE", "/mcp") => (
            "405 Method Not Allowed",
            "application/json",
            json!({"error": "This server supports POST-only streamable HTTP; SSE is not enabled"})
                .to_string()
                .into_bytes(),
        ),
        _ => (
            "404 Not Found",
            "application/json",
            json!({"error": "not found"}).to_string().into_bytes(),
        ),
    }
}

fn find_subslice(haystack: &[u8], needle: &[u8]) -> Option<usize> {
    haystack.windows(needle.len()).position(|w| w == needle)
}

// ---------------------------------------------------------------------------
// JSON-RPC message handling (shared with the stdio binary)
// ---------------------------------------------------------------------------

/// Handle one JSON-RPC message. Returns `None` for notifications.
pub async fn handle_message(state: &CoreState, msg: Value) -> Option<Value> {
    let id = msg.get("id").cloned();
    let method = msg.get("method").and_then(Value::as_str).unwrap_or("");

    let id = id?; // notification — no response

    Some(match method {
        "initialize" => json!({
            "jsonrpc": "2.0",
            "id": id,
            "result": {
                "protocolVersion": MCP_PROTOCOL_VERSION,
                "capabilities": { "tools": {} },
                "serverInfo": {
                    "name": MCP_SERVER_NAME,
                    "version": env!("CARGO_PKG_VERSION"),
                },
            },
        }),
        "ping" => json!({ "jsonrpc": "2.0", "id": id, "result": {} }),
        "tools/list" => json!({
            "jsonrpc": "2.0",
            "id": id,
            "result": { "tools": tool_descriptors() },
        }),
        "tools/call" => {
            let params = msg.get("params").cloned().unwrap_or(Value::Null);
            let name = params.get("name").and_then(Value::as_str).unwrap_or("");
            let args = params.get("arguments").cloned().unwrap_or_else(|| json!({}));
            match call_tool(state, name, args).await {
                Ok(text) => json!({
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": {
                        "content": [{ "type": "text", "text": text }],
                        "isError": false,
                    },
                }),
                Err(e) => json!({
                    "jsonrpc": "2.0",
                    "id": id,
                    "result": {
                        "content": [{ "type": "text", "text": e }],
                        "isError": true,
                    },
                }),
            }
        }
        other => json!({
            "jsonrpc": "2.0",
            "id": id,
            "error": {"code": -32601, "message": format!("Method not found: {other}")},
        }),
    })
}

// ---------------------------------------------------------------------------
// Tools
// ---------------------------------------------------------------------------

fn schema(properties: Value, required: &[&str]) -> Value {
    json!({
        "type": "object",
        "properties": properties,
        "required": required,
    })
}

fn str_prop(description: &str) -> Value {
    json!({ "type": "string", "description": description })
}

fn int_prop(description: &str) -> Value {
    json!({ "type": "integer", "description": description })
}

/// All tools exposed over MCP, in `tools/list` order.
pub fn tool_descriptors() -> Value {
    json!([
        {
            "name": "get_active_state",
            "description": "Get the app's current active workspace, collection and environment.",
            "inputSchema": schema(json!({}), &[]),
        },
        {
            "name": "list_workspaces",
            "description": "List all workspaces.",
            "inputSchema": schema(json!({}), &[]),
        },
        {
            "name": "list_collections",
            "description": "List collections in a workspace (defaults to the active workspace).",
            "inputSchema": schema(
                json!({ "workspace_id": str_prop("Workspace id (optional)") }),
                &[],
            ),
        },
        {
            "name": "get_collection_tree",
            "description": "Get a collection's full tree: folders and requests (HTTP, WebSocket, gRPC, GraphQL).",
            "inputSchema": schema(
                json!({ "collection_id": str_prop("Collection id (optional, defaults to active collection)") }),
                &[],
            ),
        },
        {
            "name": "get_request",
            "description": "Get a request by id, including method, URL, params, headers, body, auth and scripts.",
            "inputSchema": schema(
                json!({ "request_id": str_prop("Request id") }),
                &["request_id"],
            ),
        },
        {
            "name": "create_request",
            "description": "Create a new request in a collection. req_type: http (default), ws, grpc, graphql.",
            "inputSchema": schema(
                json!({
                    "collection_id": str_prop("Collection id (optional, defaults to active collection)"),
                    "name": str_prop("Request name"),
                    "req_type": str_prop("http | ws | grpc | graphql (default http)"),
                    "folder_id": str_prop("Folder id to create under (optional)"),
                }),
                &["name"],
            ),
        },
        {
            "name": "save_request",
            "description": "Save (update) a full request object, e.g. after editing URL, headers or body. Get the current shape with get_request first.",
            "inputSchema": schema(
                json!({ "request": json!({ "type": "object", "description": "Full RequestItem JSON as returned by get_request" }) }),
                &["request"],
            ),
        },
        {
            "name": "delete_request",
            "description": "Delete a request by id.",
            "inputSchema": schema(
                json!({ "request_id": str_prop("Request id") }),
                &["request_id"],
            ),
        },
        {
            "name": "send_request",
            "description": "Execute an HTTP request by id and return the response (status, time, size, headers, body). Uses the active environment for {{variable}} interpolation.",
            "inputSchema": schema(
                json!({ "request_id": str_prop("Request id") }),
                &["request_id"],
            ),
        },
        {
            "name": "list_environments",
            "description": "List environments (and their variables) for a collection (defaults to the active collection).",
            "inputSchema": schema(
                json!({ "collection_id": str_prop("Collection id (optional)") }),
                &[],
            ),
        },
        {
            "name": "set_active_environment",
            "description": "Activate an environment for a collection, or clear it by omitting environment_id.",
            "inputSchema": schema(
                json!({
                    "collection_id": str_prop("Collection id (optional, defaults to active collection)"),
                    "environment_id": str_prop("Environment id to activate (omit to clear)"),
                }),
                &[],
            ),
        },
        {
            "name": "list_history",
            "description": "List recent response history entries (status, duration, URL) newest first.",
            "inputSchema": schema(
                json!({ "limit": int_prop("Max entries (default 50)") }),
                &[],
            ),
        },
        {
            "name": "create_workspace",
            "description": "Create a new workspace.",
            "inputSchema": schema(
                json!({ "name": str_prop("Workspace name") }),
                &["name"],
            ),
        },
        {
            "name": "rename_workspace",
            "description": "Rename a workspace.",
            "inputSchema": schema(
                json!({
                    "workspace_id": str_prop("Workspace id"),
                    "name": str_prop("New name"),
                }),
                &["workspace_id", "name"],
            ),
        },
        {
            "name": "delete_workspace",
            "description": "Delete a workspace and everything in it.",
            "inputSchema": schema(
                json!({ "workspace_id": str_prop("Workspace id") }),
                &["workspace_id"],
            ),
        },
        {
            "name": "set_active_workspace",
            "description": "Switch the app's active workspace.",
            "inputSchema": schema(
                json!({ "workspace_id": str_prop("Workspace id") }),
                &["workspace_id"],
            ),
        },
        {
            "name": "create_collection",
            "description": "Create a new collection in a workspace (defaults to the active workspace).",
            "inputSchema": schema(
                json!({
                    "name": str_prop("Collection name"),
                    "workspace_id": str_prop("Workspace id (optional)"),
                }),
                &["name"],
            ),
        },
        {
            "name": "rename_collection",
            "description": "Rename a collection (defaults to the active collection).",
            "inputSchema": schema(
                json!({
                    "collection_id": str_prop("Collection id (optional)"),
                    "name": str_prop("New name"),
                }),
                &["name"],
            ),
        },
        {
            "name": "delete_collection",
            "description": "Delete a collection and all its folders/requests (defaults to the active collection).",
            "inputSchema": schema(
                json!({ "collection_id": str_prop("Collection id (optional)") }),
                &[],
            ),
        },
        {
            "name": "clone_collection",
            "description": "Duplicate a collection with all its content (defaults to the active collection).",
            "inputSchema": schema(
                json!({ "collection_id": str_prop("Collection id (optional)") }),
                &[],
            ),
        },
        {
            "name": "create_folder",
            "description": "Create a folder in a collection, optionally nested under another folder.",
            "inputSchema": schema(
                json!({
                    "name": str_prop("Folder name"),
                    "collection_id": str_prop("Collection id (optional, defaults to active collection)"),
                    "parent_folder_id": str_prop("Parent folder id for nesting (optional)"),
                }),
                &["name"],
            ),
        },
        {
            "name": "rename_folder",
            "description": "Rename a folder.",
            "inputSchema": schema(
                json!({
                    "folder_id": str_prop("Folder id"),
                    "name": str_prop("New name"),
                    "collection_id": str_prop("Collection id (optional, defaults to active collection)"),
                }),
                &["folder_id", "name"],
            ),
        },
        {
            "name": "delete_folder",
            "description": "Delete a folder and everything inside it.",
            "inputSchema": schema(
                json!({ "folder_id": str_prop("Folder id") }),
                &["folder_id"],
            ),
        },
        {
            "name": "rename_request",
            "description": "Rename a request.",
            "inputSchema": schema(
                json!({
                    "request_id": str_prop("Request id"),
                    "name": str_prop("New name"),
                }),
                &["request_id", "name"],
            ),
        },
        {
            "name": "duplicate_request",
            "description": "Duplicate a request.",
            "inputSchema": schema(
                json!({ "request_id": str_prop("Request id") }),
                &["request_id"],
            ),
        },
        {
            "name": "create_environment",
            "description": "Create a new environment in a collection (defaults to the active collection).",
            "inputSchema": schema(
                json!({
                    "name": str_prop("Environment name, e.g. staging"),
                    "collection_id": str_prop("Collection id (optional)"),
                }),
                &["name"],
            ),
        },
        {
            "name": "rename_environment",
            "description": "Rename an environment.",
            "inputSchema": schema(
                json!({
                    "environment_id": str_prop("Environment id"),
                    "name": str_prop("New name"),
                }),
                &["environment_id", "name"],
            ),
        },
        {
            "name": "delete_environment",
            "description": "Delete an environment and its variables.",
            "inputSchema": schema(
                json!({ "environment_id": str_prop("Environment id") }),
                &["environment_id"],
            ),
        },
        {
            "name": "list_variables",
            "description": "List the variables of an environment.",
            "inputSchema": schema(
                json!({ "environment_id": str_prop("Environment id") }),
                &["environment_id"],
            ),
        },
        {
            "name": "set_env_variable",
            "description": "Set a single variable (key/value) on an environment.",
            "inputSchema": schema(
                json!({
                    "environment_id": str_prop("Environment id"),
                    "key": str_prop("Variable name"),
                    "value": str_prop("Variable value"),
                }),
                &["environment_id", "key", "value"],
            ),
        },
        {
            "name": "replace_variables",
            "description": "Replace all variables of an environment at once. Each item: {key, value, enabled?, is_secret?}.",
            "inputSchema": schema(
                json!({
                    "environment_id": str_prop("Environment id"),
                    "variables": json!({
                        "type": "array",
                        "description": "Full variable list",
                        "items": {
                            "type": "object",
                            "properties": {
                                "key": { "type": "string" },
                                "value": { "type": "string" },
                                "enabled": { "type": "boolean" },
                                "is_secret": { "type": "boolean" },
                            },
                            "required": ["key", "value"],
                        },
                    }),
                }),
                &["environment_id", "variables"],
            ),
        },
    ])
}

fn arg_str<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key).and_then(Value::as_str).filter(|s| !s.is_empty())
}

fn require_str(args: &Value, key: &str) -> Result<String, String> {
    arg_str(args, key)
        .map(str::to_string)
        .ok_or_else(|| format!("Missing required argument: {key}"))
}

fn pretty<T: serde::Serialize>(value: &T) -> Result<String, String> {
    serde_json::to_string_pretty(value).map_err(|e| e.to_string())
}

/// Resolve the active workspace id, or fall back to the first workspace, so
/// most tools work without explicit ids.
async fn resolve_workspace_id(state: &CoreState) -> Result<String, String> {
    let active = workspaces::get_active_state_full(state)
        .await
        .map_err(|e| e.to_string())?;
    if let Some(id) = active.active_workspace_id {
        return Ok(id);
    }
    let list = workspaces::list_workspaces(state)
        .await
        .map_err(|e| e.to_string())?;
    list.into_iter()
        .next()
        .map(|w| w.id)
        .ok_or_else(|| "No workspace exists yet — create one in the app first".to_string())
}

/// Resolve a collection id from an optional argument, falling back to the
/// active collection, then the first collection of the workspace.
async fn resolve_collection_id(
    state: &CoreState,
    arg: Option<&str>,
) -> Result<String, String> {
    if let Some(id) = arg {
        if !id.is_empty() {
            return Ok(id.to_string());
        }
    }
    let active = workspaces::get_active_state_full(state)
        .await
        .map_err(|e| e.to_string())?;
    if let Some(id) = active.active_collection_id {
        return Ok(id);
    }
    let ws_id = resolve_workspace_id(state).await?;
    let list = collections::list_collections(state, ws_id)
        .await
        .map_err(|e| e.to_string())?;
    list.into_iter()
        .next()
        .map(|c| c.id)
        .ok_or_else(|| "No collection exists yet — create one in the app first".to_string())
}

/// Dispatch a `tools/call` invocation.
pub async fn call_tool(
    state: &CoreState,
    name: &str,
    args: Value,
) -> Result<String, String> {
    match name {
        "get_active_state" => {
            let active = workspaces::get_active_state_full(state)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&active)
        }
        "list_workspaces" => {
            let list = workspaces::list_workspaces(state)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&list)
        }
        "list_collections" => {
            let ws_id = match arg_str(&args, "workspace_id") {
                Some(id) => id.to_string(),
                None => resolve_workspace_id(state).await?,
            };
            let list = collections::list_collections(state, ws_id)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&list)
        }
        "get_collection_tree" => {
            let collection_id =
                resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let ws_id = resolve_workspace_id(state).await?;
            let tree = collections::get_collection_tree(state, ws_id, collection_id)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&tree)
        }
        "get_request" => {
            let id = require_str(&args, "request_id")?;
            let req = collections::get_request(state, id)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&req)
        }
        "create_request" => {
            let collection_id =
                resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let name = require_str(&args, "name")?;
            let req_type = arg_str(&args, "req_type").unwrap_or("http");
            let folder_id = arg_str(&args, "folder_id").map(str::to_string);
            let created = collections::create_request(
                state,
                collection_id,
                folder_id,
                name,
                req_type.to_string(),
            )
            .await
            .map_err(|e| e.to_string())?;
            pretty(&created)
        }
        "save_request" => {
            let raw = args
                .get("request")
                .cloned()
                .ok_or_else(|| "Missing required argument: request".to_string())?;
            let item: RequestItem =
                serde_json::from_value(raw).map_err(|e| format!("Invalid request: {e}"))?;
            collections::save_request(state, item)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Request saved.".to_string())
        }
        "delete_request" => {
            let id = require_str(&args, "request_id")?;
            collections::delete_request(state, id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Request deleted.".to_string())
        }
        "send_request" => {
            let id = require_str(&args, "request_id")?;
            let item = collections::get_request(state, id)
                .await
                .map_err(|e| e.to_string())?;
            let api_req = match item {
                RequestItem::Http(req) => req,
                _ => {
                    return Err("Only HTTP requests can be sent with send_request; \
                                this is a WebSocket/gRPC/GraphQL request"
                        .to_string())
                }
            };
            let response = http::send_request(state, api_req)
                .await
                .map_err(|e| e.to_string())?;
            // Cap huge bodies so MCP clients stay responsive.
            let mut value = serde_json::to_value(&response).map_err(|e| e.to_string())?;
            if let Some(body) = value.get("body").and_then(Value::as_str) {
                if body.len() > 100_000 {
                    let truncated = format!(
                        "{}…\n\n[truncated: {} bytes total]",
                        &body[..100_000],
                        body.len()
                    );
                    value["body"] = Value::String(truncated);
                }
            }
            pretty(&value)
        }
        "list_environments" => {
            let collection_id =
                resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let list =
                environments::list_environments(state, None, Some(collection_id))
                    .await
                    .map_err(|e| e.to_string())?;
            pretty(&list)
        }
        "set_active_environment" => {
            let collection_id =
                Some(resolve_collection_id(state, arg_str(&args, "collection_id")).await?);
            let environment_id = arg_str(&args, "environment_id").map(str::to_string);
            environments::set_active_environment(state, collection_id, environment_id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Active environment updated.".to_string())
        }
        "list_history" => {
            let limit = args.get("limit").and_then(Value::as_i64).unwrap_or(50);
            let entries = history::list_history(state, limit)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&entries)
        }
        "create_workspace" => {
            let name = require_str(&args, "name")?;
            let ws = workspaces::create_workspace(state, name)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&ws)
        }
        "rename_workspace" => {
            let id = require_str(&args, "workspace_id")?;
            let name = require_str(&args, "name")?;
            workspaces::rename_workspace(state, id, name)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Workspace renamed.".to_string())
        }
        "delete_workspace" => {
            let id = require_str(&args, "workspace_id")?;
            workspaces::delete_workspace(state, id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Workspace deleted.".to_string())
        }
        "set_active_workspace" => {
            let id = require_str(&args, "workspace_id")?;
            workspaces::set_active_workspace(state, id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Active workspace updated.".to_string())
        }
        "create_collection" => {
            let name = require_str(&args, "name")?;
            let ws_id = match arg_str(&args, "workspace_id") {
                Some(id) => id.to_string(),
                None => resolve_workspace_id(state).await?,
            };
            let col = collections::create_collection(state, ws_id, name)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&col)
        }
        "rename_collection" => {
            let id = resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let name = require_str(&args, "name")?;
            collections::rename_collection(state, id, name)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Collection renamed.".to_string())
        }
        "delete_collection" => {
            let id = resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            collections::delete_collection(state, id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Collection deleted.".to_string())
        }
        "clone_collection" => {
            let id = resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let col = collections::clone_collection(state, id)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&col)
        }
        "create_folder" => {
            let name = require_str(&args, "name")?;
            let collection_id =
                resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let parent = arg_str(&args, "parent_folder_id").map(str::to_string);
            let folder =
                collections::create_folder(state, collection_id, parent, name)
                    .await
                    .map_err(|e| e.to_string())?;
            pretty(&folder)
        }
        "rename_folder" => {
            let folder_id = require_str(&args, "folder_id")?;
            let name = require_str(&args, "name")?;
            let collection_id =
                resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            collections::rename_folder(state, collection_id, folder_id, name)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Folder renamed.".to_string())
        }
        "delete_folder" => {
            let id = require_str(&args, "folder_id")?;
            collections::delete_folder(state, id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Folder deleted.".to_string())
        }
        "rename_request" => {
            let id = require_str(&args, "request_id")?;
            let name = require_str(&args, "name")?;
            collections::rename_request(state, id, name)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Request renamed.".to_string())
        }
        "duplicate_request" => {
            let id = require_str(&args, "request_id")?;
            let req = collections::duplicate_request(state, id)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&req)
        }
        "create_environment" => {
            let name = require_str(&args, "name")?;
            let collection_id =
                resolve_collection_id(state, arg_str(&args, "collection_id")).await?;
            let env =
                environments::create_environment(state, None, collection_id, name)
                    .await
                    .map_err(|e| e.to_string())?;
            pretty(&env)
        }
        "rename_environment" => {
            let id = require_str(&args, "environment_id")?;
            let name = require_str(&args, "name")?;
            environments::rename_environment(state, id, name)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Environment renamed.".to_string())
        }
        "delete_environment" => {
            let id = require_str(&args, "environment_id")?;
            environments::delete_environment(state, id)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Environment deleted.".to_string())
        }
        "list_variables" => {
            let id = require_str(&args, "environment_id")?;
            let vars = environments::list_variables(state, None, None, id)
                .await
                .map_err(|e| e.to_string())?;
            pretty(&vars)
        }
        "set_env_variable" => {
            let id = require_str(&args, "environment_id")?;
            let key = require_str(&args, "key")?;
            let value = require_str(&args, "value")?;
            environments::set_env_variable(state, id, key, value)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Variable set.".to_string())
        }
        "replace_variables" => {
            let id = require_str(&args, "environment_id")?;
            let raw = args
                .get("variables")
                .and_then(Value::as_array)
                .ok_or_else(|| "Missing required argument: variables".to_string())?;
            let variables: Vec<veyak_models::EnvironmentVariable> = raw
                .iter()
                .map(|v| {
                    let key = v
                        .get("key")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_string();
                    veyak_models::EnvironmentVariable {
                        id: uuid::Uuid::new_v4().to_string(),
                        environmentid: id.clone(),
                        key,
                        value: v
                            .get("value")
                            .and_then(Value::as_str)
                            .unwrap_or("")
                            .to_string(),
                        enabled: v
                            .get("enabled")
                            .and_then(Value::as_bool)
                            .unwrap_or(true),
                        is_secret: v
                            .get("is_secret")
                            .or_else(|| v.get("isSecret"))
                            .and_then(Value::as_bool)
                            .unwrap_or(false),
                    }
                })
                .collect();
            environments::replace_variables(state, id, variables)
                .await
                .map_err(|e| e.to_string())?;
            Ok("Variables replaced.".to_string())
        }
        other => Err(format!("Unknown tool: {other}")),
    }
}

/// Shared state slot type for [`CoreState`].
pub type McpServerSlot = Mutex<Option<McpServerHandle>>;
