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
//! All protocol machinery — version negotiation, `server/discover`, result
//! shaping (`resultType`, `_meta`, caching hints), header validation and the
//! transports themselves — is provided by the official [`rmcp`] SDK, which
//! targets spec revision 2026-07-28 and still serves legacy
//! initialize-handshake clients (2025-03-26 and newer). This module only
//! owns the tool catalog ([`tool_descriptors`]) and the tool dispatch
//! ([`dispatch_tool`]).
//!
//! The HTTP server binds loopback only (`127.0.0.1`) and answers:
//! - `POST /mcp`     — JSON-RPC 2.0 (server/discover / tools/list / tools/call;
//!   legacy: initialize / ping)
//! - `GET  /health`  — liveness probe for the settings UI

use rmcp::model::{
    CacheScope, CallToolRequestParams, CallToolResponse, CallToolResult, ContentBlock,
    Implementation, ListToolsResult, PaginatedRequestParams, ServerCapabilities, ServerConfig,
    Tool,
};
use rmcp::service::RequestContext;
use rmcp::transport::streamable_http_server::{
    session::local::LocalSessionManager, StreamableHttpServerConfig, StreamableHttpService,
};
use rmcp::{ErrorData as McpError, RoleServer, ServerHandler};
use serde_json::{json, Value};
use tokio::net::TcpListener;
use tokio::sync::{oneshot, Mutex};
use tokio::task::JoinHandle;
use tokio_util::sync::CancellationToken;

use veyak_models::{AppSettings, RequestItem};

use crate::commands::{collections, environments, history, workspaces};
use crate::http;
use crate::state::CoreState;

pub const MCP_SERVER_NAME: &str = "veyak";
pub const DEFAULT_MCP_PORT: u32 = 7331;

/// Caching hint for `tools/list`: the tool set is static per build, so a long
/// TTL is safe and enables client-side caching (spec 2026-07-28, SEP-2549).
const CACHE_TTL_MS: u64 = 300_000;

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

    let ct = CancellationToken::new();
    let service = StreamableHttpService::new(
        move || Ok::<_, std::io::Error>(VeyakMcp::new(state)),
        LocalSessionManager::default().into(),
        // Plain JSON responses: every request here is a simple
        // request/response (no server-initiated streams), and the settings
        // UI probes expect ordinary JSON. No legacy sessions either — the
        // server keeps no per-connection state.
        StreamableHttpServerConfig::default()
            .with_json_response(true)
            .with_legacy_session_mode(false)
            .with_cancellation_token(ct.child_token()),
    );

    let router = axum::Router::new().route_service("/mcp", service).route(
        "/health",
        axum::routing::get(|| async {
            axum::Json(json!({"status": "ok", "name": MCP_SERVER_NAME}))
        }),
    );

    let (shutdown_tx, shutdown_rx) = oneshot::channel::<()>();
    let task = tokio::spawn(async move {
        let _ = axum::serve(listener, router)
            .with_graceful_shutdown(async move {
                let _ = shutdown_rx.await;
                ct.cancel();
            })
            .await;
    });

    log::info!("MCP server listening on http://127.0.0.1:{port}/mcp");
    Ok(McpServerHandle {
        port,
        shutdown: shutdown_tx,
        task,
    })
}

/// Run the MCP server over stdio (the `veyak-mcp` binary's entry point).
/// stdout is the protocol channel — all diagnostics must go to stderr.
pub async fn serve_stdio(state: &'static CoreState) -> Result<(), String> {
    use rmcp::{transport::stdio, ServiceExt};
    let service = VeyakMcp::new(state)
        .serve(stdio())
        .await
        .map_err(|e| format!("MCP stdio startup failed: {e}"))?;
    service
        .waiting()
        .await
        .map(|_| ())
        .map_err(|e| format!("MCP stdio server error: {e}"))
}

// ---------------------------------------------------------------------------
// Server handler (protocol machinery lives in rmcp)
// ---------------------------------------------------------------------------

/// MCP server handler over the app's core state. The SDK implements
/// `initialize` (legacy), `server/discover` (modern), version negotiation and
/// result shaping; we only provide identity, the tool list and tool calls.
#[derive(Clone)]
pub struct VeyakMcp {
    state: &'static CoreState,
}

impl VeyakMcp {
    pub fn new(state: &'static CoreState) -> Self {
        Self { state }
    }
}

impl ServerHandler for VeyakMcp {
    fn get_info(&self) -> ServerConfig {
        ServerConfig::new(ServerCapabilities::builder().enable_tools().build())
            .with_server_info(Implementation::new(
                MCP_SERVER_NAME,
                env!("CARGO_PKG_VERSION"),
            ))
            .with_instructions(
                "Veyak API studio — manage workspaces, collections, requests, \
                 environments and history, and send HTTP requests.",
            )
    }

    fn list_tools(
        &self,
        _request: Option<PaginatedRequestParams>,
        _context: RequestContext<RoleServer>,
    ) -> impl std::future::Future<Output = Result<ListToolsResult, McpError>> + Send + '_ {
        std::future::ready(Ok(list_tools_result()))
    }

    fn call_tool(
        &self,
        request: CallToolRequestParams,
        _context: RequestContext<RoleServer>,
    ) -> impl std::future::Future<Output = Result<CallToolResponse, McpError>> + Send + '_ {
        async move {
            let args = Value::Object(request.arguments.unwrap_or_default());
            // Tool failures are tool results (isError: true), not protocol
            // errors — the caller should read the message.
            let result = match dispatch_tool(self.state, request.name.as_ref(), args).await {
                Ok(text) => CallToolResult::success(vec![ContentBlock::text(text)]),
                Err(e) => CallToolResult::error(vec![ContentBlock::text(e)]),
            };
            Ok(result.into())
        }
    }
}

/// Build the `tools/list` result from the JSON catalog, with the caching
/// hints the 2026-07-28 revision requires on cacheable results.
fn list_tools_result() -> ListToolsResult {
    let tools: Vec<Tool> = serde_json::from_value(tool_descriptors()).unwrap_or_default();
    ListToolsResult::with_all_items(tools)
        .with_ttl_ms(CACHE_TTL_MS)
        .with_cache_scope(CacheScope::Public)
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
    args.get(key)
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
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
async fn resolve_collection_id(state: &CoreState, arg: Option<&str>) -> Result<String, String> {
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
pub async fn dispatch_tool(state: &CoreState, name: &str, args: Value) -> Result<String, String> {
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
                        .to_string());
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
            let list = environments::list_environments(state, None, Some(collection_id))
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
            let folder = collections::create_folder(state, collection_id, parent, name)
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
            let env = environments::create_environment(state, None, collection_id, name)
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
                        enabled: v.get("enabled").and_then(Value::as_bool).unwrap_or(true),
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

#[cfg(test)]
mod tests {
    use super::*;

    fn test_state() -> CoreState {
        let dir = std::env::temp_dir().join(format!("veyak-mcp-test-{}", uuid::Uuid::new_v4()));
        CoreState::init_at(dir).expect("test state")
    }

    #[test]
    fn tool_catalog_converts_to_rmcp_tools() {
        let result = list_tools_result();
        assert_eq!(result.ttl_ms, Some(CACHE_TTL_MS));
        assert_eq!(result.cache_scope, Some(CacheScope::Public));
        assert_eq!(result.tools.len(), 31);
        for tool in &result.tools {
            assert!(!tool.name.is_empty());
            assert!(tool.description.is_some());
            assert_eq!(
                tool.input_schema.get("type").and_then(Value::as_str),
                Some("object")
            );
        }
        // Deterministic order (spec 2026-07-28 SHOULD): first tool is stable.
        assert_eq!(result.tools[0].name.as_ref(), "get_active_state");
    }

    #[test]
    fn server_identity_advertises_tools() {
        let state = Box::leak(Box::new(test_state()));
        let info = VeyakMcp::new(state).get_info();
        assert!(info.capabilities.tools.is_some());
        assert_eq!(info.server_info.name, MCP_SERVER_NAME);
        assert!(info.instructions.is_some());
    }

    #[tokio::test]
    async fn dispatch_unknown_tool_is_a_tool_error() {
        let state = test_state();
        let err = dispatch_tool(&state, "no_such_tool", json!({}))
            .await
            .unwrap_err();
        assert!(err.contains("Unknown tool"));
    }

    #[tokio::test]
    async fn dispatch_get_active_state_works_on_empty_state() {
        let state = test_state();
        let out = dispatch_tool(&state, "get_active_state", json!({}))
            .await
            .expect("active state");
        assert!(out.contains("activeWorkspaceId"));
    }
}
