# AGENTS.md — Veyak

Guidance for AI agents (and humans) writing code in this repository.

## Repository layout

- `app/` — Flutter desktop app (the only UI; the React/Tauri frontend is gone)
- `crates/veyak-core` — frontend-agnostic core (state, engines, command logic)
- `crates/veyak-bridge` — flutter_rust_bridge surface between the app and core
- `crates/veyak-mcp` — MCP server (stdio binary); tool logic lives in `veyak_core::mcp`
- `crates/veyak-{models,db,error,auth,grpc,graphql,import-export}` — shared libraries

## Required checks before committing

Run all of these from the repo root and make them pass:

```bash
# 1. Rust formatting (CI enforces this — cargo fmt --check)
cargo fmt

# 2. Rust compiles
cargo check --workspace

# 3. Flutter static analysis (zero issues)
cd app && flutter analyze

# 4. Flutter tests
flutter test

# 5. Linux bundle builds (verifies the Rust bridge links)
flutter build linux --debug
```

## Rules

### Rust
- Never add a dependency on `tauri` to any crate — the Tauri shell is deleted;
  the core is frontend-agnostic.
- `#[tauri::command]` attributes are forbidden; bridge functions live in
  `crates/veyak-bridge/src/api/`.
- After changing any bridged API or model, regenerate the Dart bindings:
  `cd app && flutter_rust_bridge_codegen generate`
- No `println!`/`print!` in library code — stdout is the MCP stdio protocol
  channel. Use `log::info!`/`log::error!` instead.

### Flutter / Dart
- The UI kit is `app/lib/ui/studio_ui.dart` — do not import
  `package:flutter/material.dart`; build on Studio controls.
- Never mutate a `TextEditingController` or insert/remove an `OverlayEntry`
  during build/layout — defer to `addPostFrameCallback`. (This caused the
  `!semantics.parentDataDirty` floods.)
- `Container(color: …)` creates a `ColoredBox`, not a decoration — use
  `decoration: BoxDecoration(color: …)` when you also need `clipBehavior`.
- Store mutations go through the `*Store` classes in `app/lib/state/`; widgets
  watch them via `provider`.

### MCP tools
- Add new tools in `crates/veyak-core/src/mcp.rs` (descriptor + dispatch) so
  both the stdio binary and the in-app HTTP server share them. Protocol
  machinery (version negotiation, `server/discover`, result shaping,
  transports) comes from the official `rmcp` SDK (spec 2026-07-28) — do not
  hand-roll JSON-RPC handling.
- Verify with a real JSON-RPC session:
  `printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' | ./target/debug/veyak-mcp`
  and a modern-era probe:
  `printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"server/discover","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientCapabilities":{}}}}' | ./target/debug/veyak-mcp`

### CI/CD
- `.github/workflows/ci.yml` runs fmt + cargo check + flutter analyze/test +
  a Linux release-bundle build. Keep it green.
- Releases are cut by merging a `release/vX.Y.Z` PR; `release.yml` bumps
  `app/pubspec.yaml`, the crate versions, and `update_store.dart`'s
  `currentVersion`, then builds Flutter bundles and publishes `latest.json`.
