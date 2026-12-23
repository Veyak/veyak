<div align="center">

<img src="public/icon.png" alt="Veyak Logo - Native, Offline-First Multi-Protocol API Studio" width="108" height="108" style="border-radius: 22px; box-shadow: 0 0 40px rgba(99, 102, 241, 0.45);" />

# ⚡ Veyak ⚡

### The API Studio Your AI Agents Can Drive
**A native, offline-first multi-protocol API studio — with a built-in MCP server (spec 2026-07-28) that lets Claude, Cursor, opencode and any MCP client read, write and execute your API workspace.**

[![Download](https://img.shields.io/github/v/release/Veyak/veyak?style=for-the-badge&color=6366F1&label=Download)](https://github.com/Veyak/veyak/releases/latest)
[![GitHub Stars](https://img.shields.io/github/stars/Veyak/veyak?style=for-the-badge&logo=github&color=FACC15)](https://github.com/Veyak/veyak/stargazers)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=for-the-badge)](LICENSE)
[![MCP](https://img.shields.io/badge/MCP-2026--07--28-8B5CF6?style=for-the-badge)](https://modelcontextprotocol.io)
[![Platform](https://img.shields.io/badge/Platform-macOS%20%7C%20Windows%20%7C%20Linux-lightgrey?style=for-the-badge)](https://github.com/Veyak/veyak/releases/latest)

<p align="center">
  <a href="#for-ai-agents">For AI Agents</a> •
  <a href="#for-developers">For Developers</a> •
  <a href="#download">Download</a> •
  <a href="#features">Features</a> •
  <a href="#keyboard-shortcuts">Shortcuts</a> •
  <a href="https://veyak.app/">Website</a>
</p>

<img width="100%" alt="Veyak demo — native API studio with a built-in MCP server" src="docs/assets/veyak-demo.gif" />

</div>

---

## For AI Agents

Veyak ships a **first-class MCP (Model Context Protocol) server** — your AI assistant doesn't just talk about your APIs, it *operates* them: browse workspaces, inspect requests, edit headers, manage environments, and execute real HTTP calls against your local services.

- **Spec 2026-07-28, dual-era** — built on the official [`rmcp`](https://crates.io/crates/rmcp) Rust SDK. Modern per-request clients and legacy `initialize`-handshake clients (2024-11-05 → 2025-11-25) are both served.
- **42 tools** — workspaces, collections, folders, requests, environments, variables, history, themes, import/export, and `send_request` for live HTTP execution.
- **Resources** — read-only browsing over `veyak://` URIs: `veyak://workspaces`, `veyak://collection/{id}/tree`, `veyak://request/{id}`, `veyak://history/{id}`, and more.
- **Two transports** — a standalone stdio binary (`veyak-mcp`) and an in-app Streamable HTTP server on `127.0.0.1` (toggle + port in **Settings → MCP Server**).

### Connect your agent

**stdio** (Claude Desktop, Cursor, opencode, …):

```json
{ "mcpServers": { "veyak": { "command": "veyak-mcp" } } }
```

**HTTP** (in-app server, default port `7331`):

```json
{ "mcpServers": { "veyak": { "url": "http://127.0.0.1:7331/mcp" } } }
```

Then ask your agent things like:

> *"List my collections, find the login request, point it at staging, and run it."*

---

## For Developers

Most modern API tools have drifted away from developer needs: bloated Chromium runtimes that hog gigabytes of memory, forced cloud logins just to ping `localhost`, and sensitive API keys saved in unencrypted text files.

Veyak is engineered around five fundamental pillars:

### 1. 🛡️ Native OS Keyring Encryption
Your API keys, bearer tokens, OAuth credentials, and environment secrets never live in unencrypted plaintext JSON on disk. Veyak integrates directly with your operating system's native keychain (**macOS Keychain**, **Windows Credential Manager**, **Linux Secret Service / libsecret**).

### 2. 🚀 Native Systems Engineering (Rust core + Flutter UI)
No Electron. No bundled Chromium. A high-performance Rust core (`veyak-core`) with a native Flutter desktop shell:
- **Sub-100ms cold starts** — launches instantly when inspiration strikes.
- **< 60 MB RAM footprint** — leaves resources free for containers, microservices, and compilers.
- **< 20 MB installer** — tiny on disk, lightning-fast to download and update.

### 3. 🌐 True Multi-Protocol Unification
Veyak doesn't treat non-REST protocols as an afterthought:
- **REST / HTTP/2** with full verb and body support.
- **gRPC Studio** with dynamic Protobuf schema reflection, unary calls, and full streaming (client, server, and bidirectional).
- **WebSocket Inspector** with persistent connections and live millisecond timeline feed.
- **GraphQL Studio** with schema introspection, query/mutation builders, and real-time subscriptions over WebSockets.

### 4. ⚡ Embedded QuickJS Scripting Engine
Automate pre-request token generation, sign custom headers, and validate response assertions using modern JavaScript. Unlike tools that spin up heavy background Node.js processes, Veyak embeds the ultra-fast **QuickJS** engine directly within its Rust binary — near-instant execution, zero extra runtime dependencies.

### 5. 🔒 100% Offline-First & Zero Vendor Lock-in
- **Zero Login Walls:** Never create an account just to test an API endpoint.
- **Local-First Privacy:** All collections, environments, and histories live in a fast local database on your device (`veyak-db`). Zero telemetry, zero cloud tracking.
- **Frictionless Migration:** Lossless 1-click import and export for Postman Collections, Insomnia v4/v5, and cURL commands. Your data always belongs to you.

---

## Download

Get the latest native build for your platform from the **[Releases Page](https://github.com/Veyak/veyak/releases/latest)** or the **[Official Website](https://veyak.app/)**:

| Platform | Download | Architecture / Format |
| :--- | :---: | :---: |
| **macOS** | [Download](https://github.com/Veyak/veyak/releases/latest) | Universal `.dmg` (Apple Silicon & Intel) |
| **Windows** | [Download](https://github.com/Veyak/veyak/releases/latest) | Native `.msi` / `.exe` installer |
| **Linux** | [Download](https://github.com/Veyak/veyak/releases/latest) | Portable `.AppImage` / `.deb` package |

> **Seamless Updates:** Veyak includes an integrated, cryptographically verified updater to keep your studio up-to-date with zero friction.

---

## Features

### 🔌 Multi-Protocol Engine
- **REST / HTTP:** Full support for `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS`. Path and query parameters, dynamic form-data / multipart file uploads, URL-encoded payloads, raw body formats (JSON, XML, YAML, Plaintext), and auth presets (Bearer, OAuth 2.0 PKCE, Basic Auth, API Key).
- **gRPC Studio:** Load `.proto` files or dynamically introspect endpoints via Server Reflection. Execute unary calls, client-streaming, server-streaming, and bidirectional streaming powered by native Rust `tonic`.
- **WebSocket Inspector:** Establish persistent `ws://` and `wss://` connections, monitor real-time frame feeds with millisecond timestamps, inspect incoming/outgoing payloads, and save reusable frame presets.
- **GraphQL Studio:** Run queries, mutations, and subscriptions with automated schema introspection, autocompleting field explorer, variable substitution, and WebSocket transport support.

### 🤖 Agent-Native (MCP)
- **Embedded MCP server** (spec 2026-07-28) with 42 tools and `veyak://` resources — see [For AI Agents](#for-ai-agents).
- **Dual transport:** stdio binary for agent CLI configs, in-app Streamable HTTP server for always-on local agents.
- **Dual-era compatibility:** modern per-request clients and legacy `initialize` clients both work.

### ⚙️ Developer Ergonomics & Scripting
- **Pre & Post-Request Scripting:** JavaScript hooks with access to request metadata and environment variables. Compute hashes, timestamps, and chain tokens across requests.
- **Collection-Scoped Environments:** Isolate environments per collection or workspace. Interpolate `{{variable}}` syntax across URLs, headers, params, auth, and payloads.
- **Interactive Command Palette (`⌘K` / `Ctrl+K`):** Instantly jump between requests, collections, environments, and settings without touching the mouse.
- **Request & Response History Drawer:** Audit past executions, inspect headers and payloads, and re-execute historical requests with one click.
- **Theme Engine + Registry:** 1-click theme manager with live hover previews, plus a public theme registry at [veyak.app/themes](https://veyak.app/themes) — install community themes without leaving the app.
- **Resizable Layout & Split Panes:** Persistent, flexible panes tailored for wide monitors and multi-tasking workflows.

---

## Architectural Comparison

| Dimension | Legacy Web-Wrapper Clients (Postman / Insomnia) | Veyak Native Studio |
| :--- | :--- | :--- |
| **Runtime Architecture** | Heavy Electron bundle (Chromium + Node.js) | **Native Rust core + Flutter shell** |
| **AI Agent Access** | None / proprietary cloud copilots | **Built-in MCP server (spec 2026-07-28), local & free** |
| **Idle Memory Consumption** | ~600 MB – 1.5 GB RAM | **< 60 MB RAM** |
| **Cold Start Time** | 3.0s – 10.0s | **< 100 ms** |
| **Account Requirement** | Mandatory cloud account / login walls | **100% Offline-First (No account required)** |
| **Secret & Token Security** | Plaintext files on disk or third-party cloud | **Native OS Keyring (macOS Keychain, Windows Credential Manager, Linux Secret Service)** |
| **Scripting Runtime** | External Node.js or V8 child processes | **Embedded QuickJS in Rust (Zero-overhead)** |
| **Multi-Protocol Depth** | Fragmented or bolt-on plugins | **Native REST, gRPC (Unary + Streaming), WS, GraphQL Subscriptions** |
| **Data Privacy & Telemetry** | Cloud sync default, usage tracking | **Zero telemetry, 100% local database (`veyak-db`)** |
| **Application Package Size** | ~200 MB – 500 MB download | **< 20 MB download** |

---

## Keyboard Shortcuts

Designed for speed and keyboard-first developer workflows:

| Action | macOS | Windows / Linux |
| :--- | :---: | :---: |
| **Send Request** | <kbd>⌘</kbd> + <kbd>Enter</kbd> | <kbd>Ctrl</kbd> + <kbd>Enter</kbd> |
| **Save Request** | <kbd>⌘</kbd> + <kbd>S</kbd> | <kbd>Ctrl</kbd> + <kbd>S</kbd> |
| **New Request Tab** | <kbd>⌘</kbd> + <kbd>T</kbd> | <kbd>Ctrl</kbd> + <kbd>T</kbd> |
| **Command Palette** | <kbd>⌘</kbd> + <kbd>K</kbd> / <kbd>⌘</kbd> + <kbd>P</kbd> | <kbd>Ctrl</kbd> + <kbd>K</kbd> / <kbd>Ctrl</kbd> + <kbd>P</kbd> |
| **Toggle Request History** | <kbd>⌘</kbd> + <kbd>H</kbd> | <kbd>Ctrl</kbd> + <kbd>H</kbd> |
| **Open Settings** | <kbd>⌘</kbd> + <kbd>,</kbd> | <kbd>Ctrl</kbd> + <kbd>,</kbd> |

---

## Migration & Interoperability

Switching to Veyak takes seconds. You can import existing assets directly:

- **Postman:** Collections (`v2.1`), Environment files, and Global variables.
- **Insomnia:** Workspaces and environments (`v4` & `v5` JSON/YAML).
- **cURL:** Paste any `curl` command directly into the URL bar to auto-populate headers, method, and body.
- **Export:** Export collections at any time in portable Veyak JSON, Postman, or Insomnia formats.

---

## Contributing

Veyak is open-source and built for the developer community. Contributions, suggestions, and bug reports are warmly welcome!

1. Check open [Issues](https://github.com/Veyak/veyak/issues) or start a discussion.
2. Fork the repository, create your feature branch, and submit a [Pull Request](https://github.com/Veyak/veyak/pulls).

---

## Show Your Support

If you love using Veyak, give the project a **Star (⭐️)** on [GitHub](https://github.com/Veyak/veyak)! It helps more developers discover a faster, more private way to test APIs.

---

## License & Author

Distributed under the **MIT License**. See [LICENSE](LICENSE) for details.

Crafted with ❤️ by [**Hrithik Dhakrey**](https://github.com/iamdhakrey)
- **Website & Docs**: [veyak.app](https://veyak.app/)
