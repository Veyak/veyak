# veyak-mcp

MCP (Model Context Protocol) server for Veyak. It lets AI agents and MCP
clients (Claude Desktop, Cursor, opencode, …) read and drive everything the
Veyak app manages: workspaces, collections, requests, environments and
history — and execute HTTP requests.

The server speaks JSON-RPC 2.0 over **stdio** (newline-delimited JSON, per
the MCP stdio transport) and shares the app's on-disk data directory
(`~/.local/share/com.iamdhakrey.veyak` on Linux), so it always sees the same
data as the running app.

## Build & install

```bash
cargo build -p veyak-mcp --release
cp target/release/veyak-mcp ~/.local/bin/   # or anywhere on PATH
```

## Register with an MCP client

**Claude Desktop** (`claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "veyak": { "command": "veyak-mcp" }
  }
}
```

**opencode** (`opencode.json`):

```json
{
  "mcp": {
    "veyak": { "type": "local", "command": ["veyak-mcp"], "enabled": true }
  }
}
```

**Cursor**: Settings → MCP → add a stdio server with command `veyak-mcp`.

## Tools

| Tool | Description |
|---|---|
| `get_active_state` | Active workspace / collection / environment |
| `list_workspaces` | All workspaces |
| `list_collections` | Collections in a workspace (default: active) |
| `get_collection_tree` | Folders + requests of a collection |
| `get_request` | Full request (method, URL, headers, body, auth, scripts) |
| `create_request` | New request (`http` / `ws` / `grpc` / `graphql`) |
| `save_request` | Update a full request object |
| `delete_request` | Delete a request |
| `send_request` | Execute an HTTP request, returns status/time/headers/body |
| `list_environments` | Environments + variables for a collection |
| `set_active_environment` | Activate/clear an environment |
| `list_history` | Recent response history |

Most id arguments are optional and fall back to the app's active
workspace/collection, so `send_request` after `get_collection_tree` is a
two-call flow.

## Example session

```jsonc
→ {"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}
← {"jsonrpc":"2.0","id":1,"result":{"protocolVersion":"2024-11-05", ...}}
→ {"jsonrpc":"2.0","id":2,"method":"tools/call",
   "params":{"name":"send_request","arguments":{"request_id":"…"}}}
← {"jsonrpc":"2.0","id":2,"result":{"content":[{"type":"text",
   "text":"{\"status\":200, …}"}],"isError":false}}
```
