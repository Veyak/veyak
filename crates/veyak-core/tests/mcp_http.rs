//! End-to-end check of the in-app MCP HTTP server (Streamable HTTP transport
//! via the official `rmcp` SDK, spec revision 2026-07-28): dual-era dispatch,
//! header validation, and the health probe, over a real TCP socket.

use serde_json::{json, Value};
use veyak_core::mcp;
use veyak_core::state::CoreState;
use veyak_models::{AppSettings, McpSettings};

const PV: &str = "io.modelcontextprotocol/protocolVersion";
const CC: &str = "io.modelcontextprotocol/clientCapabilities";
const MODERN: &str = "2026-07-28";

async fn spawn_server(port: u32) -> (&'static CoreState, reqwest::Client, String) {
    let dir = std::env::temp_dir().join(format!("veyak-mcp-http-test-{}", uuid::Uuid::new_v4()));
    let state: &'static CoreState =
        Box::leak(Box::new(CoreState::init_at(dir).expect("test state")));
    let settings = AppSettings {
        mcp: McpSettings {
            enabled: true,
            port,
        },
        ..Default::default()
    };
    mcp::sync_with_settings(state, &settings).await;
    (
        state,
        reqwest::Client::new(),
        format!("http://127.0.0.1:{port}"),
    )
}

fn modern_body(id: i64, method: &str) -> Value {
    json!({
        "jsonrpc": "2.0", "id": id, "method": method,
        "params": {"_meta": { PV: MODERN, CC: {} }},
    })
}

#[tokio::test]
async fn http_modern_and_legacy_flows() {
    let (state, client, base) = spawn_server(17331).await;
    let url = format!("{base}/mcp");

    // Health probe for the settings UI.
    let resp = client.get(format!("{base}/health")).send().await.unwrap();
    assert_eq!(resp.status(), 200);

    // Modern tools/list with the required mirrored headers.
    let resp = client
        .post(&url)
        .header("Accept", "application/json, text/event-stream")
        .header("MCP-Protocol-Version", MODERN)
        .header("Mcp-Method", "tools/list")
        .json(&modern_body(1, "tools/list"))
        .send()
        .await
        .unwrap();
    assert_eq!(resp.status(), 200);
    let body: Value = resp.json().await.unwrap();
    assert_eq!(body["result"]["resultType"], "complete");
    assert!(body["result"]["ttlMs"].as_u64().unwrap() > 0);
    assert_eq!(body["result"]["cacheScope"], "public");
    assert!(!body["result"]["tools"].as_array().unwrap().is_empty());

    // server/discover advertises the modern revision.
    let resp = client
        .post(&url)
        .header("Accept", "application/json, text/event-stream")
        .header("MCP-Protocol-Version", MODERN)
        .header("Mcp-Method", "server/discover")
        .json(&modern_body(2, "server/discover"))
        .send()
        .await
        .unwrap();
    assert_eq!(resp.status(), 200);
    let body: Value = resp.json().await.unwrap();
    assert!(body["result"]["supportedVersions"]
        .as_array()
        .unwrap()
        .contains(&json!(MODERN)));

    // Legacy initialize handshake still works — no modern headers required.
    let resp = client
        .post(&url)
        .header("Accept", "application/json, text/event-stream")
        .json(&json!({
            "jsonrpc": "2.0", "id": 3, "method": "initialize",
            "params": {
                "protocolVersion": "2025-06-18",
                "capabilities": {},
                "clientInfo": {"name": "legacy-test", "version": "0"},
            },
        }))
        .send()
        .await
        .unwrap();
    assert_eq!(resp.status(), 200);
    let body: Value = resp.json().await.unwrap();
    assert!(body["result"]["protocolVersion"].is_string());
    assert_eq!(body["result"]["serverInfo"]["name"], mcp::MCP_SERVER_NAME);

    // Legacy tools/list keeps the old result shape (no resultType).
    let resp = client
        .post(&url)
        .header("Accept", "application/json, text/event-stream")
        .json(&json!({"jsonrpc": "2.0", "id": 4, "method": "tools/list"}))
        .send()
        .await
        .unwrap();
    assert_eq!(resp.status(), 200);
    let body: Value = resp.json().await.unwrap();
    assert!(body["result"].get("resultType").is_none());
    assert!(!body["result"]["tools"].as_array().unwrap().is_empty());

    if let Some(handle) = state.mcp_server.lock().await.take() {
        handle.stop().await;
    }
}
