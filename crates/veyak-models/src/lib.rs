use serde::{Deserialize, Serialize};
use ts_rs::TS;

use std::{collections::BTreeMap, str::FromStr};

// ── Models ──────────────────────────────────────────────────────────────
#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct AuthTokens {
    pub access_token: String,
    pub refresh_token: Option<String>,
    pub id_token: Option<String>,
    pub expires_in: u64,
    pub expires_at: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct User {
    pub sub: String,
    #[ts(optional)]
    pub name: Option<String>,
    #[ts(optional)]
    pub email: Option<String>,
    #[ts(optional)]
    pub picture: Option<String>,
    #[ts(optional)]
    pub updated_at: Option<String>,
}

/// Persistent auth state saved to `auth.yaml`.
#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct AuthState {
    pub user: Option<User>,
    pub tokens: Option<AuthTokens>,
}

/// In-flight PKCE session (kept in memory, not persisted).
#[derive(Debug, Clone)]
pub struct PkceSession {
    pub state: String,
    pub code_verifier: String,
    pub loopback_uri: String,
}

// ---------------------------------------------------------------------
// Requests
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[ts(export, export_to = "models.ts")]
pub enum HttpMethod {
    #[serde(rename = "GET")]
    Get,
    #[serde(rename = "POST")]
    Post,
    #[serde(rename = "PUT")]
    Put,
    #[serde(rename = "PATCH")]
    Patch,
    #[serde(rename = "DELETE")]
    Delete,
    #[serde(rename = "OPTIONS")]
    Options,
    #[serde(rename = "HEAD")]
    Head,
    #[serde(rename = "WS")]
    Ws,
    #[serde(rename = "QUERY")]
    Query,
}

impl HttpMethod {
    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn as_reqwest(&self) -> reqwest::Method {
        match self {
            HttpMethod::Get => reqwest::Method::GET,
            HttpMethod::Post => reqwest::Method::POST,
            HttpMethod::Put => reqwest::Method::PUT,
            HttpMethod::Patch => reqwest::Method::PATCH,
            HttpMethod::Delete => reqwest::Method::DELETE,
            HttpMethod::Options => reqwest::Method::OPTIONS,
            HttpMethod::Head => reqwest::Method::HEAD,
            HttpMethod::Query => reqwest::Method::QUERY,

            HttpMethod::Ws => panic!("WS requests should not go through the HTTP pipeline"),
        }
    }

    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn as_str(&self) -> &'static str {
        match self {
            HttpMethod::Get => "GET",
            HttpMethod::Post => "POST",
            HttpMethod::Put => "PUT",
            HttpMethod::Patch => "PATCH",
            HttpMethod::Delete => "DELETE",
            HttpMethod::Options => "OPTIONS",
            HttpMethod::Head => "HEAD",
            HttpMethod::Ws => "WS",
            HttpMethod::Query => "QUERY",
        }
    }
}

impl FromStr for HttpMethod {
    type Err = String;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        // Case-insensitive matching
        match s.to_uppercase().as_str() {
            "GET" => Ok(HttpMethod::Get),
            "POST" => Ok(HttpMethod::Post),
            "PUT" => Ok(HttpMethod::Put),
            "PATCH" => Ok(HttpMethod::Patch),
            "DELETE" => Ok(HttpMethod::Delete),
            "OPTIONS" => Ok(HttpMethod::Options),
            "HEAD" => Ok(HttpMethod::Head),
            "WS" => Ok(HttpMethod::Ws),
            "QUERY" => Ok(HttpMethod::Query),
            _ => Err(format!("Invalid HTTP method: {}", s)),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, TS)]
#[ts(export, export_to = "models.ts")]
pub struct KeyValueRow {
    pub id: String,
    pub key: String,
    pub value: String,
    pub enabled: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, TS)]
#[ts(export, export_to = "models.ts")]
pub struct CookieRow {
    pub id: String,
    pub name: String,
    pub value: String,
    pub domain: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct BasicAuth {
    pub username: String,
    pub password: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[ts(export, export_to = "models.ts")]
pub struct BearerAuth {
    pub token: String,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum ApiKeyTarget {
    Header,
    Query,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ApiKeyAuth {
    pub key: String,
    pub value: String,
    pub add_to: ApiKeyTarget,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum AuthType {
    #[default]
    None,
    Basic,
    Bearer,
    ApiKey,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct AuthConfig {
    #[serde(rename = "type")]
    pub auth_type: AuthType,
    pub basic: Option<BasicAuth>,
    pub bearer: Option<BearerAuth>,
    pub api_key: Option<ApiKeyAuth>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct UploadedFile {
    pub id: String,
    pub name: String,
    pub size_bytes: u64,
    /// Absolute filesystem path, populated by the `pick_files` command
    /// (native file dialog), giving the backend real disk access for
    /// multipart uploads.
    pub path: String,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "kebab-case")]
#[ts(export, export_to = "models.ts")]
pub enum BodyMode {
    Json,
    FormData,
    Urlencoded,
    Raw,
    Multipart,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct RequestBody {
    pub mode: Option<BodyMode>,
    #[ts(optional)]
    pub raw: Option<String>,
    #[ts(optional)]
    pub form_data: Option<Vec<KeyValueRow>>,
    #[ts(optional)]
    pub url_encoded: Option<Vec<KeyValueRow>>,
    #[ts(optional)]
    pub files: Option<Vec<UploadedFile>>,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS, Default)]
#[serde(rename_all = "lowercase")]
#[ts(export, export_to = "models.ts")]
pub enum ScriptLanguage {
    #[default]
    Javascript,
    Python,
    Go,
    Rust,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ScriptTestResult {
    pub name: String,
    pub passed: bool,
    pub error: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ApiRequest {
    pub id: String,
    #[serde(default)]
    pub collection_id: String,
    #[serde(default)]
    pub folder_id: Option<String>,
    #[serde(default)]
    pub sort_order: i64,
    pub name: String,
    pub method: HttpMethod,
    pub url: String,
    pub params: Vec<KeyValueRow>,
    pub headers: Vec<KeyValueRow>,
    pub cookies: Vec<CookieRow>,
    pub auth: AuthConfig,
    pub body: RequestBody,
    /// Script snippet executed before the request is sent.
    /// Has access to `request` and `environment` objects via the `veyak` namespace.
    /// Can mutate the request or set env vars via `veyak.environment.set("key", "value")`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub pre_request_script: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub pre_request_language: Option<ScriptLanguage>,
    /// Script snippet executed after the response is received.
    /// Has access to `request`, `response`, and `environment` objects via the `veyak` namespace.
    /// Can extract values and store them in env vars via `veyak.environment.set("key", "value")`.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub post_request_script: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub post_request_language: Option<ScriptLanguage>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ApiResponse {
    pub status: u16,
    pub status_text: String,
    pub time_ms: u64,
    pub size_bytes: u64,
    pub headers: BTreeMap<String, String>,
    pub cookies: Vec<CookieRow>,
    pub body: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub console_output: Option<Vec<String>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub test_results: Option<Vec<ScriptTestResult>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[ts(optional)]
    pub env_updates: Option<BTreeMap<String, String>>,
}

// ---------------------------------------------------------------------
// Workspaces / collections / folders
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct AdditionType {
    pub id: String,
    pub label: String,
    pub icon: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Workspace {
    pub id: String,
    pub name: String,
    pub created_at: String,
    pub updated_at: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Collection {
    pub id: String,
    pub workspace_id: String,
    pub name: String,
    pub sort_order: i64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub active_environment_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Folder {
    pub id: String,
    pub collection_id: String,
    pub parent_folder_id: Option<String>,
    pub name: String,
    pub sort_order: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(tag = "type", rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum RequestItem {
    Http(ApiRequest),
    Grpc(GrpcRequest),
    #[serde(rename = "graphql")]
    #[ts(rename = "graphql")]
    GraphQL(GraphQlRequest),
}

impl RequestItem {
    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn id(&self) -> &str {
        match self {
            RequestItem::Http(r) => &r.id,
            RequestItem::Grpc(r) => &r.id,
            RequestItem::GraphQL(r) => &r.id,
        }
    }

    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn collection_id(&self) -> &str {
        match self {
            RequestItem::Http(r) => &r.collection_id,
            RequestItem::Grpc(r) => &r.collection_id,
            RequestItem::GraphQL(r) => &r.collection_id,
        }
    }

    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn folder_id(&self) -> Option<&str> {
        match self {
            RequestItem::Http(r) => r.folder_id.as_deref(),
            RequestItem::Grpc(r) => r.folder_id.as_deref(),
            RequestItem::GraphQL(r) => r.folder_id.as_deref(),
        }
    }

    pub fn sort_order(&self) -> i64 {
        match self {
            RequestItem::Http(r) => r.sort_order,
            RequestItem::Grpc(r) => r.sort_order,
            RequestItem::GraphQL(r) => r.sort_order,
        }
    }
}

/// Nested tree shape sent to the frontend for rendering the sidebar in
/// one shot, rather than making it re-assemble flat rows.
#[derive(Debug, Clone, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct CollectionTree {
    pub collection: Collection,
    pub folders: Vec<FolderNode>,
    /// Requests directly under the collection root (no folder).
    pub requests: Vec<RequestItem>,
}

#[derive(Debug, Clone, Serialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct FolderNode {
    pub folder: Folder,
    pub children: Vec<FolderNode>,
    pub requests: Vec<RequestItem>,
}

// ---------------------------------------------------------------------
// Environments
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct EnvironmentVariable {
    pub id: String,
    pub environmentid: String,
    pub key: String,
    pub value: String,
    pub enabled: bool,
    pub is_secret: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Environment {
    pub id: String,
    #[serde(default)]
    #[serde(alias = "workspaceId")]
    #[serde(alias = "workspace_id")]
    pub collection_id: String,
    pub name: String,
    pub sort_order: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct EnvironmentWithVariables {
    pub environment: Environment,
    pub variables: Vec<EnvironmentVariable>,
}

// ---------------------------------------------------------------------
// History
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct HistoryEntry {
    pub id: String,
    pub request_id: Option<String>,
    pub name: Option<String>,
    pub method: HttpMethod,
    pub url: String,
    pub status: u16,
    pub duration_ms: i64,
    pub created_at: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub response: Option<ApiResponse>,
}

// ---------------------------------------------------------------------
// Import / Export
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ImportSummary {
    pub collections_count: usize,
    pub folders_count: usize,
    pub requests_count: usize,
    pub environments_count: usize,
    pub warnings: Vec<String>,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default, TS)]
#[serde(rename_all = "lowercase")]
#[ts(export, export_to = "models.ts")]
pub enum ImportFormat {
    #[default]
    Auto,
    Postman,
    PostmanEnvironment,
    Insomnia,
    Yaak,
    Veyak,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default, TS)]
#[serde(rename_all = "lowercase")]
#[ts(export, export_to = "models.ts")]
pub enum ExportFormat {
    #[default]
    Postman,
    Insomnia,
    Yaak,
    Veyak,
}

// ---------------------------------------------------------------------
// Settings — follow-redirect / TLS / proxy behavior, all the way down
// to a single persisted JSON blob (see migrations/0001_init.sql).
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct FontSettings {
    pub app_font_family: String,
    pub font_family: String,
    pub custom_font_path: Option<String>,
    pub font_size: u32,
    pub line_height: f32,
    pub enable_ligatures: bool,
}

impl Default for FontSettings {
    fn default() -> Self {
        Self {
            app_font_family: "Inter".to_string(),
            font_family: "Fira Code, monospace".to_string(),
            custom_font_path: None,
            font_size: 14,
            line_height: 1.5,
            enable_ligatures: true,
        }
    }
}

/// Embedded MCP (Model Context Protocol) server settings — when enabled the
/// app itself serves MCP over HTTP on `127.0.0.1`, so AI agents and tools
/// can drive the app without installing a separate binary.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct McpSettings {
    pub enabled: bool,
    pub port: u32,
}

impl Default for McpSettings {
    fn default() -> Self {
        Self {
            enabled: false,
            port: 7331,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct AppSettings {
    pub follow_redirects: bool,
    pub max_redirects: u32,
    /// When `false`, the HTTP client is built with
    /// `danger_accept_invalid_certs(true)` — i.e. self-signed / invalid
    /// certs are accepted. Named for clarity in the UI ("Validate SSL
    /// certificates" toggle) rather than mirroring reqwest's "danger_*"
    /// naming directly.
    pub verify_ssl_certificates: bool,
    pub timeout_ms: u64,
    pub user_agent: String,
    pub proxy_url: Option<String>,
    #[serde(default)]
    pub font: FontSettings,
    #[serde(default)]
    pub mcp: McpSettings,
    /// How many runs to keep per workflow; older runs are pruned.
    #[serde(default = "default_workflow_run_retention")]
    pub workflow_run_retention: u32,
}

fn default_workflow_run_retention() -> u32 {
    50
}

impl Default for AppSettings {
    fn default() -> Self {
        Self {
            follow_redirects: true,
            max_redirects: 10,
            verify_ssl_certificates: true,
            timeout_ms: 30_000,
            user_agent: format!("Veyak/{}", env!("CARGO_PKG_VERSION")),
            proxy_url: None,
            font: FontSettings::default(),
            mcp: McpSettings::default(),
            workflow_run_retention: default_workflow_run_retention(),
        }
    }
}

// ---------------------------------------------------------------------
// Themes
// ---------------------------------------------------------------------

/// Mirrors the `@theme` tokens in the frontend's `src/index.css`. Custom
/// themes are just a different value set for the same keys — the
/// frontend applies a theme by writing these as CSS custom properties
/// on `:root` at runtime (see commands/themes.rs doc comment).
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(default, rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ThemeUI {
    pub color_bg: String,
    pub color_panel: String,
    pub color_panel_raised: String,
    pub color_border: String,
    pub color_border_muted: String,
    pub color_text_primary: String,
    pub color_text_secondary: String,
    pub color_text_muted: String,
    pub color_primary: String,
    pub color_primary_hover: String,
    pub color_secondary: String,
    pub color_success: String,
    pub color_error: String,
    pub color_warning: String,
    pub method_get: String,
    pub method_post: String,
    pub method_put: String,
    pub method_delete: String,
    pub method_patch: String,
    pub method_query: String,
    pub method_ws: String,
    pub method_grpc: String,
    pub method_graphql: String,
    pub radius_md: String,
    pub radius_lg: String,
}

impl Default for ThemeUI {
    fn default() -> Self {
        Self {
            color_bg: "#0D1117".to_string(),
            color_panel: "#161B22".to_string(),
            color_panel_raised: "#1C2129".to_string(),
            color_border: "#30363D".to_string(),
            color_border_muted: "#21262D".to_string(),
            color_text_primary: "#F0F6FC".to_string(),
            color_text_secondary: "#9198A1".to_string(),
            color_text_muted: "#656C76".to_string(),
            color_primary: "#8B5CF6".to_string(),
            color_primary_hover: "#9D74F8".to_string(),
            color_secondary: "#3B82F6".to_string(),
            color_success: "#10B981".to_string(),
            color_error: "#EF4444".to_string(),
            color_warning: "#F59E0B".to_string(),
            method_get: "#2EA043".to_string(),
            method_post: "#388BFD".to_string(),
            method_put: "#F7681D".to_string(),
            method_delete: "#FF445E".to_string(),
            method_patch: "#FFB833".to_string(),
            method_query: "#9D74F8".to_string(),
            method_ws: "#792DFF".to_string(),
            method_grpc: "#9D74F8".to_string(),
            method_graphql: "#E30372".to_string(),
            radius_md: "8px".to_string(),
            radius_lg: "10px".to_string(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum ThemeVariant {
    #[default]
    Dark,
    Light,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(default, rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ThemeSyntax {
    pub comment: String,
    pub property: String,
    pub string: String,
    pub number: String,
    pub null: String,
    pub function: String,
    pub variable: String,
    pub attribute: String,
    pub class_name: String,
    pub boolean: String,
    pub keyword: String,
    pub punctuation: String,
    pub operator: String,
}

impl Default for ThemeSyntax {
    fn default() -> Self {
        Self {
            comment: "#8B949E".to_string(),
            property: "#79C0FF".to_string(),
            string: "#7EE787".to_string(),
            number: "#D2A8FF".to_string(),
            null: "#FFAB70".to_string(),
            function: "#FFAB70".to_string(),
            variable: "#FFAB70".to_string(),
            attribute: "#FFAB70".to_string(),
            class_name: "#FFAB70".to_string(),
            boolean: "#FFAB70".to_string(),
            keyword: "#FF7B72".to_string(),
            punctuation: "#C9D1D9".to_string(),
            operator: "#F2CC60".to_string(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[serde(default, rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ThemeTokens {
    pub ui: ThemeUI,
    pub syntax: ThemeSyntax,
}

pub fn default_schema() -> String {
    "https://veyak.iamdhakrey.dev/schemas/themes/1.0.0.json".to_string()
}

fn default_theme_version() -> String {
    "1.0.0".to_string()
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Theme {
    #[serde(rename = "$schema", default = "default_schema")]
    pub schema: String,
    pub id: String,
    pub name: String,
    #[serde(default = "default_theme_version")]
    pub version: String,
    #[serde(default)]
    pub description: String,
    #[serde(default)]
    pub author: String,
    #[serde(default)]
    pub repository: String,
    #[serde(default)]
    pub license: String,
    #[serde(default)]
    pub tags: Vec<String>,
    #[serde(default)]
    pub variant: ThemeVariant,
    #[serde(default)]
    pub is_builtin: bool,
    #[serde(default)]
    pub tokens: ThemeTokens,
}

impl Default for Theme {
    fn default() -> Self {
        Self {
            schema: default_schema(),
            id: "custom-theme".to_string(),
            name: "Custom Theme".to_string(),
            version: "1.0.0".to_string(),
            description: String::new(),
            author: String::new(),
            repository: String::new(),
            license: "MIT".to_string(),
            tags: Vec::new(),
            variant: ThemeVariant::Dark,
            is_builtin: false,
            tokens: ThemeTokens::default(),
        }
    }
}

// ---------------------------------------------------------------------
// Plugins
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum PluginHook {
    PreRequest,
    PostResponse,
}

/// `manifest.json` shape every plugin folder must provide.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct PluginManifest {
    pub id: String,
    pub name: String,
    pub version: String,
    #[serde(default)]
    pub description: String,
    /// Path to the JS entry file, relative to the plugin's own folder.
    pub entry: String,
    /// Which lifecycle hooks this plugin implements. The entry script is
    /// expected to define a top-level function per hook it declares here
    /// — `preRequest(ctx)` and/or `postResponse(ctx)`.
    pub hooks: Vec<PluginHook>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct PluginRecord {
    pub id: String,
    pub name: String,
    pub version: String,
    pub description: String,
    pub enabled: bool,
    pub install_path: String,
    pub hooks: Vec<PluginHook>,
    pub installed_at: String,
}

// ---------------------------------------------------------------------
// Active app state (last-selected workspace / environment / theme)
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Serialize, Deserialize, Default, TS)]
#[ts(export, export_to = "models.ts")]
#[serde(rename_all = "camelCase")]
pub struct ActiveState {
    pub active_workspace_id: Option<String>,
    pub active_environment_id: Option<String>,
    pub active_theme_id: Option<String>,
    pub active_collection_id: Option<String>,
    pub active_folder_id: Option<String>,
    pub active_item_id: Option<String>,
    #[serde(default)]
    pub collection_active_environments: std::collections::HashMap<String, String>,
}

// --------------------------------------------------------------------
// Websocket
// --------------------------------------------------------------------

/// A saved message template the user creates for reuse — persisted to
/// YAML alongside the request that owns it.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct WsSavedMessage {
    pub id: String,
    pub name: String,
    pub data: String,
}

/// Payload emitted over the Tauri event channel for each WS frame
/// (both sent and received).
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct WsEvent {
    pub connection_id: String,
    pub direction: String,
    pub data: String,
    pub timestamp: String,
}

// -------------------------------------------------------
// gRPC
// -------------------------------------------------------

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum GrpcMethodType {
    #[serde(rename = "Unary")]
    Unary,
    #[serde(rename = "ClientStreaming")]
    ClientStreaming,
    #[serde(rename = "ServerStreaming")]
    ServerStreaming,
    #[serde(rename = "BidirectionalStreaming")]
    BidirectionalStreaming,
}

impl GrpcMethodType {
    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn as_reqwest(&self) -> reqwest::Method {
        match self {
            GrpcMethodType::Unary => reqwest::Method::GET,
            GrpcMethodType::ClientStreaming => reqwest::Method::POST,
            GrpcMethodType::ServerStreaming => reqwest::Method::PUT,
            GrpcMethodType::BidirectionalStreaming => reqwest::Method::PATCH,
        }
    }

    #[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(ignore))]
    pub fn as_str(&self) -> &'static str {
        match self {
            GrpcMethodType::Unary => "GET",
            GrpcMethodType::ClientStreaming => "POST",
            GrpcMethodType::ServerStreaming => "PUT",
            GrpcMethodType::BidirectionalStreaming => "PATCH",
        }
    }
}

impl FromStr for GrpcMethodType {
    type Err = String;

    fn from_str(s: &str) -> Result<Self, Self::Err> {
        // Case-insensitive matching
        match s.to_uppercase().as_str() {
            "UNARY" => Ok(GrpcMethodType::Unary),
            "CLIENTSTREAMING" => Ok(GrpcMethodType::ClientStreaming),
            "SERVERSTREAMING" => Ok(GrpcMethodType::ServerStreaming),
            "BIDIRECTIONALSTREAMING" => Ok(GrpcMethodType::BidirectionalStreaming),
            _ => Err(format!("Invalid gRPC method: {}", s)),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum GrpcEventType {
    #[default]
    Info,
    Error,
    ClientMessage,
    ServerMessage,
    ConnectionStart,
    ConnectionEnd,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export, export_to = "models.ts")]
pub enum GrpcStreamType {
    Unary,
    ServerStream,
    ClientStream,
    BidiStream,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GrpcMethod {
    pub name: String,
    pub full_name: String,
    pub request_type: String,
    pub response_type: String,
    pub stream_type: GrpcStreamType,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GrpcService {
    pub name: String,
    pub full_name: String,
    pub methods: Vec<GrpcMethod>,
}

/// Represents an imported `.proto` file in the workspace
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ProtoFile {
    pub id: String,
    pub name: String,
    /// Absolute path to the .proto file on disk
    pub path: String,
    /// Import paths needed by `protoc` (the `-I` flags)
    pub include_dirs: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GrpcRequest {
    pub id: String,
    #[serde(default)]
    pub collection_id: String,
    #[serde(default)]
    pub folder_id: Option<String>,
    pub name: String,
    #[serde(default)]
    pub sort_order: i64,
    /// e.g. "grpc.postman-echo.com:443"
    pub url: String,
    /// e.g. "helloworld.Greeter"
    pub service: String,
    /// e.g. "SayHello"
    pub method: String,
    pub method_type: GrpcMethodType,

    /// Equivalent to HTTP headers
    pub metadata: Vec<KeyValueRow>,
    pub auth: AuthConfig,

    /// JSON representation of the Protobuf message payload
    pub message: String,

    /// If true, use server reflection instead of local proto files
    pub use_reflection: bool,
    /// IDs of `ProtoFile` records to compile against if reflection is false
    pub proto_file_ids: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GrpcResponse {
    /// gRPC status code (e.g., 0 for OK, 14 for Unavailable)
    pub status: u16,
    pub status_text: String,
    pub time_ms: u64,
    pub size_bytes: u64,
    /// Response metadata (including trailing metadata)
    pub metadata: BTreeMap<String, String>,
    /// Decoded JSON representation of the returned Protobuf message
    pub message: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GrpcStreamEvent {
    pub connection_id: String,
    pub direction: String, // "Sent" | "Received"
    pub message: String,
    pub timestamp: String,
}

// -------------------------------------------------------
// GraphQL
// -------------------------------------------------------

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, Default, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum GraphQlRequestType {
    #[default]
    Query,
    Mutation,
    Subscription,
}

/// A persisted GraphQL request item stored in a collection.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlRequest {
    pub id: String,
    #[serde(default)]
    pub collection_id: String,
    #[serde(default)]
    pub folder_id: Option<String>,
    pub name: String,
    #[serde(default = "default_graphql_method")]
    pub method: String,
    #[serde(default)]
    pub sort_order: i64,
    /// The GraphQL endpoint URL
    pub url: String,
    /// The query / mutation / subscription document text
    pub query: String,
    /// JSON-encoded variables object (empty string = no variables)
    #[serde(default)]
    pub variables: String,
    #[serde(default)]
    #[ts(optional)]
    pub operation_name: Option<String>,
    pub headers: Vec<KeyValueRow>,
    pub auth: AuthConfig,
    pub request_type: GraphQlRequestType,
}

fn default_graphql_method() -> String {
    "GRAPHQL".to_string()
}

impl Default for GraphQlRequest {
    fn default() -> Self {
        Self {
            id: String::new(),
            collection_id: String::new(),
            folder_id: None,
            name: "Untitled GraphQL".to_string(),
            method: "GRAPHQL".to_string(),
            sort_order: 0,
            url: String::new(),
            query: String::new(),
            variables: String::new(),
            operation_name: None,
            headers: Vec::new(),
            auth: AuthConfig::default(),
            request_type: GraphQlRequestType::Query,
        }
    }
}

/// Response returned by `graphql_execute`.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlResponse {
    pub status: u16,
    pub status_text: String,
    pub time_ms: u64,
    pub size_bytes: u64,
    pub headers: BTreeMap<String, String>,
    /// Pretty-printed `data` field, or `None` if absent
    #[ts(optional)]
    pub data: Option<String>,
    /// Pretty-printed `errors` array, or `None` if absent
    #[ts(optional)]
    pub errors: Option<String>,
    /// Pretty-printed `extensions` object, or `None` if absent
    #[ts(optional)]
    pub extensions: Option<String>,
}

/// An event emitted over the Tauri `graphql://event` channel
/// for each subscription message (data, error, complete, connecting).
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlSubscriptionEvent {
    pub connection_id: String,
    /// "data" | "error" | "complete" | "connecting"
    pub event_type: String,
    /// JSON-stringified payload
    pub payload: String,
    pub timestamp: String,
}

// ── Schema types (returned by introspection) ──────────────────────────

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlTypeRef {
    pub kind: String,
    #[ts(optional)]
    pub name: Option<String>,
    #[ts(optional)]
    pub of_type: Option<Box<GraphQlTypeRef>>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlArg {
    pub name: String,
    #[ts(optional)]
    pub description: Option<String>,
    pub type_ref: GraphQlTypeRef,
    #[ts(optional)]
    pub default_value: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlField {
    pub name: String,
    #[ts(optional)]
    pub description: Option<String>,
    pub type_ref: GraphQlTypeRef,
    pub args: Vec<GraphQlArg>,
    pub is_deprecated: bool,
    #[ts(optional)]
    pub deprecation_reason: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlEnumValue {
    pub name: String,
    #[ts(optional)]
    pub description: Option<String>,
    pub is_deprecated: bool,
    #[ts(optional)]
    pub deprecation_reason: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlSchemaType {
    pub name: String,
    /// OBJECT | SCALAR | INTERFACE | UNION | ENUM | INPUT_OBJECT
    pub kind: String,
    #[ts(optional)]
    pub description: Option<String>,
    pub fields: Vec<GraphQlField>,
    pub input_fields: Vec<GraphQlArg>,
    pub enum_values: Vec<GraphQlEnumValue>,
}

/// The top-level schema returned by introspection.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct GraphQlSchema {
    #[ts(optional)]
    pub query_type: Option<String>,
    #[ts(optional)]
    pub mutation_type: Option<String>,
    #[ts(optional)]
    pub subscription_type: Option<String>,
    pub types: Vec<GraphQlSchemaType>,
}

// ---------------------------------------------------------------------
// Workflows — chained requests with conditional branching
// ---------------------------------------------------------------------

/// A workflow: an ordered chain of request steps with status-code-driven
/// branching and variable extraction between steps.
///
/// Example: login → create pool → create volume → assign volume to user,
/// where each step extracts values (token, pool id, volume id) from its
/// response for later steps to use via `{{variable}}` interpolation.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Workflow {
    pub id: String,
    pub workspace_id: String,
    pub name: String,
    #[serde(default)]
    pub description: String,
    #[serde(default)]
    pub steps: Vec<WorkflowStep>,
    /// Manual node positions from the graph editor. Steps without an entry
    /// use the automatic layered layout.
    #[serde(default)]
    pub layout: Vec<WorkflowNodePos>,
    /// Fail a step before sending when any enabled field still contains an
    /// unresolved `{{variable}}` placeholder.
    #[serde(default = "default_true")]
    pub strict_variables: bool,
    /// Overall run timeout in seconds.
    #[serde(default = "default_workflow_timeout_secs")]
    pub timeout_secs: u64,
    /// Merge script `env_updates` back into the workflow variables after
    /// each step.
    #[serde(default = "default_true")]
    pub import_script_vars: bool,
    /// Fail the step when a pre/post-request script test fails.
    #[serde(default = "default_true")]
    pub fail_on_script_test_failure: bool,
    /// Run inputs: overridable at run time, defaults may use built-ins.
    #[serde(default)]
    pub inputs: Vec<WorkflowInput>,
    /// Teardown steps run after the main flow ALWAYS (success, failure,
    /// cancel or timeout), in order, best-effort. They can use `run_if`
    /// and all variables gathered so far.
    #[serde(default)]
    pub teardown: Vec<WorkflowStep>,
    pub created_at: String,
    pub updated_at: String,
}

pub(crate) fn default_true() -> bool {
    true
}

fn default_workflow_timeout_secs() -> u64 {
    600
}

/// A node's canvas position in the workflow graph editor.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct WorkflowNodePos {
    pub step_id: String,
    pub x: f64,
    pub y: f64,
}

/// One step in a workflow: execute a saved request, extract variables from
/// its response, then branch on the HTTP status code.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct WorkflowStep {
    pub id: String,
    pub name: String,
    /// The saved request to execute for this step.
    pub request_id: String,
    /// Values to extract from the response into workflow variables.
    #[serde(default)]
    pub extract: Vec<StepExtraction>,
    /// Status rules evaluated in order; first match wins. When no rule
    /// matches, the default action is `Continue`.
    #[serde(default)]
    pub on_status: Vec<StatusRule>,
    /// Maximum number of times this step may execute in one run (loop
    /// guard). Defaults to 10 when unset.
    #[serde(default)]
    pub max_visits: Option<u32>,
    /// Per-step HTTP timeout override in milliseconds; falls back to the
    /// global settings timeout when unset.
    #[serde(default)]
    pub timeout_ms: Option<u64>,
    /// Condition branches evaluated in order BEFORE `on_status`; first
    /// match wins, no match falls through to `on_status`.
    #[serde(default)]
    pub conditions: Vec<ConditionRule>,
    /// Assertions evaluated after extraction; any failure fails the step
    /// (unless `continue_on_failure`).
    #[serde(default)]
    pub expect: Vec<Assertion>,
    /// Skip the step when this condition is false (recorded as `skipped`).
    #[serde(default)]
    #[ts(optional)]
    pub run_if: Option<Condition>,
    /// Set workflow variables after a successful step (values may
    /// interpolate), e.g. `pool_created=true`.
    #[serde(default)]
    pub set: Vec<SetVariable>,
    /// When true, a failed assertion does not fail the step.
    #[serde(default)]
    pub continue_on_failure: bool,
}

/// Maps a response value to a workflow variable.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct StepExtraction {
    /// Source path: `body.token`, `body.data.id`, `header.Authorization`, …
    pub from: String,
    /// Workflow variable name, usable as `{{name}}` in later steps.
    pub to: String,
    /// Mark the extracted value as a secret: it is masked (`***`) in
    /// persisted runs and API output. Names matching the built-in secret
    /// pattern are always masked regardless of this flag.
    #[serde(default)]
    pub secret: bool,
    /// When true (default), a missing path fails the step. When false, the
    /// variable is simply not set.
    #[serde(default = "default_true")]
    pub required: bool,
    /// Fallback value used when the path is not found in the response.
    #[serde(default)]
    pub default: Option<String>,
}

/// Variable names matching this pattern are treated as secrets:
/// `(?i)(token|secret|password|passwd|authorization|api[-_]?key|cookie|bearer)`.
/// Implemented without a regex dependency: lowercase, strip `-`/`_`, then
/// substring-match — equivalent semantics.
pub fn is_secret_variable_name(name: &str) -> bool {
    let normalized: String = name
        .chars()
        .filter(|c| *c != '-' && *c != '_')
        .flat_map(|c| c.to_lowercase())
        .collect();
    const NEEDLES: [&str; 8] = [
        "token",
        "secret",
        "password",
        "passwd",
        "authorization",
        "apikey",
        "cookie",
        "bearer",
    ];
    NEEDLES.iter().any(|n| normalized.contains(n))
}

/// A status-code rule: when the step's response status matches `status`,
/// take `action`. `status: 0` matches any status (catch-all).
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct StatusRule {
    pub status: u16,
    pub action: StepAction,
    /// Match a whole status class (2, 3, 4, 5 for 2xx/3xx/4xx/5xx).
    /// Precedence: exact `status` > `status_class` > catch-all (0).
    #[serde(default)]
    #[ts(optional)]
    pub status_class: Option<u8>,
}

/// Comparison operator for conditions and assertions.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum ConditionOp {
    Exists,
    NotExists,
    Empty,
    NotEmpty,
    Eq,
    Ne,
    Gt,
    Gte,
    Lt,
    Lte,
    Contains,
    NotContains,
    /// Regex match.
    Matches,
}

/// A condition over a response or the workflow variables.
///
/// `path` sources:
/// - `body.*` — legacy dot-path (`body.data.id`) or JSONPath (`$.pools[?(@.name=='x')].id`)
/// - `header.*` — a response header (case-insensitive)
/// - `status` — the HTTP status code
/// - `var.<name>` — a workflow variable
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Condition {
    pub path: String,
    pub op: ConditionOp,
    /// Right-hand side for comparison ops; unused by exists/empty ops.
    #[serde(default)]
    #[ts(optional)]
    pub value: Option<String>,
}

/// A condition branch: when `when` matches, take `action`. Evaluated in
/// order, first match wins, BEFORE `on_status`.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ConditionRule {
    pub when: Condition,
    pub action: StepAction,
}

/// An assertion evaluated after extraction; a failure fails the step
/// (unless the step's `continue_on_failure`).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct Assertion {
    pub path: String,
    pub op: ConditionOp,
    #[serde(default)]
    #[ts(optional)]
    pub value: Option<String>,
    #[serde(default)]
    #[ts(optional)]
    pub message: Option<String>,
}

/// The recorded outcome of one assertion within a step.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct AssertionResult {
    pub path: String,
    pub passed: bool,
    #[ts(optional)]
    pub actual: Option<String>,
    #[ts(optional)]
    pub message: Option<String>,
}

/// Set a workflow variable after a successful step (value may interpolate).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct SetVariable {
    pub name: String,
    pub value: String,
}

/// A workflow run input: overridable at run time, with an optional default
/// (which may use built-in variables like `{{$shortuuid}}`).
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct WorkflowInput {
    pub name: String,
    #[serde(default)]
    #[ts(optional)]
    pub default: Option<String>,
    #[serde(default)]
    pub secret: bool,
    #[serde(default)]
    pub description: String,
}

/// Retry backoff strategy.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "snake_case")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum RetryBackoff {
    Fixed,
    /// delay * 2^(attempt-1), capped at 30s.
    Exponential,
}

/// What to do after a step's response matches a status rule.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum StepAction {
    /// Continue to the next step in order.
    Continue,
    /// Jump to a specific step by id (e.g. re-login on 401).
    Goto { step_id: String },
    /// Stop the workflow, marking it successful.
    Stop,
    /// Stop the workflow, marking it failed.
    Fail,
    /// Re-run the SAME step after a delay, up to `max_attempts` times.
    Retry {
        max_attempts: u32,
        delay_ms: u64,
        #[serde(default)]
        #[ts(optional)]
        backoff: Option<RetryBackoff>,
    },
}

/// A recorded workflow execution.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct WorkflowRun {
    pub id: String,
    pub workflow_id: String,
    pub status: WorkflowRunStatus,
    #[serde(default)]
    pub steps: Vec<StepRunResult>,
    pub started_at: String,
    #[ts(optional)]
    pub finished_at: Option<String>,
    /// Outcome of the teardown phase (the run `status` stays the main
    /// flow's result).
    #[serde(default)]
    #[ts(optional)]
    pub teardown_status: Option<TeardownStatus>,
}

/// Outcome of a workflow's teardown phase.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum TeardownStatus {
    /// All teardown steps succeeded.
    Success,
    /// Some teardown steps failed.
    Partial,
    /// Every teardown step failed.
    Failed,
    /// No teardown steps, or all were skipped by `run_if`.
    Skipped,
}

/// A live progress event emitted while a workflow runs.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase", tag = "type", content = "data")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum WorkflowRunEvent {
    RunStarted {
        run_id: String,
    },
    StepStarted {
        run_id: String,
        step_id: String,
        step_name: String,
    },
    StepFinished {
        run_id: String,
        result: Box<StepRunResult>,
    },
    /// Terminal event: the run completed (any status) and was persisted.
    /// Carries the full secret-masked run record.
    RunFinished {
        run_id: String,
        run: Box<WorkflowRun>,
    },
    /// The run never started (validation errors, not found, already
    /// running). Terminal.
    RunError {
        message: String,
    },
}

/// Severity of a workflow validation issue.
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub enum ValidationSeverity {
    /// Blocks the run.
    Error,
    /// Advisory only.
    Warning,
}

/// A structured workflow validation finding.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
#[cfg_attr(feature = "frb-codegen", flutter_rust_bridge::frb(non_opaque))]
pub struct ValidationIssue {
    pub severity: ValidationSeverity,
    /// The step the issue belongs to, when applicable.
    #[serde(default)]
    #[ts(optional)]
    pub step_id: Option<String>,
    /// Stable machine-readable code (e.g. `missing-goto-target`).
    pub code: String,
    /// Human-readable explanation.
    pub message: String,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub enum WorkflowRunStatus {
    Running,
    Success,
    Failed,
    Cancelled,
}

/// The recorded outcome of one step within a workflow run.
#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct StepRunResult {
    pub step_id: String,
    pub step_name: String,
    /// HTTP status code of the step's response, when it executed.
    #[ts(optional)]
    pub status: Option<u16>,
    pub time_ms: i64,
    /// Variables extracted by this step: (name, value).
    #[serde(default)]
    pub extracted: Vec<ExtractedValue>,
    /// The branch taken: "continue", "goto:<stepId>", "stop", "fail",
    /// "retry", "skipped".
    pub action_taken: String,
    #[ts(optional)]
    pub error: Option<String>,
    /// Which attempt this execution was (1-based; >1 means a Retry fired).
    #[serde(default = "default_one")]
    pub attempt: u32,
    /// True when the step was skipped by `run_if`.
    #[serde(default)]
    pub skipped: bool,
    /// Assertion outcomes for this step.
    #[serde(default)]
    pub assertions: Vec<AssertionResult>,
    /// True when this step ran as part of the teardown phase.
    #[serde(default)]
    pub is_teardown: bool,
    /// Which condition rule matched (its 0-based index), when a condition
    /// rule drove the branch.
    #[serde(default)]
    #[ts(optional)]
    pub condition_matched: Option<u32>,
    /// The request as sent (method, final URL, headers, body), truncated
    /// to 64 KB and secret-masked.
    #[serde(default)]
    #[ts(optional)]
    pub request: Option<RequestSnapshot>,
    /// The response (status, headers, body), truncated to 64 KB and
    /// secret-masked.
    #[serde(default)]
    #[ts(optional)]
    pub response: Option<ResponseSnapshot>,
}

/// A secret-masked snapshot of the request as sent.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct RequestSnapshot {
    pub method: String,
    pub url: String,
    #[serde(default)]
    pub headers: Vec<KeyValueRow>,
    #[serde(default)]
    #[ts(optional)]
    pub body: Option<String>,
}

/// A secret-masked snapshot of the response.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ResponseSnapshot {
    pub status: u16,
    #[serde(default)]
    pub headers: std::collections::BTreeMap<String, String>,
    #[serde(default)]
    pub body: String,
}

pub(crate) fn default_one() -> u32 {
    1
}

#[derive(Debug, Clone, Serialize, Deserialize, TS)]
#[serde(rename_all = "camelCase")]
#[ts(export, export_to = "models.ts")]
pub struct ExtractedValue {
    pub name: String,
    pub value: String,
    /// Set by the engine when the extraction rule was marked secret or the
    /// name matches [`is_secret_variable_name`]. Persisted runs mask the
    /// value as `***`.
    #[serde(default)]
    pub secret: bool,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_theme_partial_deserialization_json() {
        let raw_json = r##"{
            "id": "my-legacy-theme",
            "name": "My Legacy Theme",
            "tokens": {
                "ui": {
                    "colorBg": "#121212",
                    "colorPrimary": "#FF00FF"
                },
                "syntax": {
                    "keyword": "#FF0000"
                }
            }
        }"##;

        let theme: Theme =
            serde_json::from_str(raw_json).expect("should deserialize partial JSON theme");
        assert_eq!(theme.id, "my-legacy-theme");
        assert_eq!(theme.name, "My Legacy Theme");
        assert_eq!(theme.tokens.ui.color_bg, "#121212");
        assert_eq!(theme.tokens.ui.color_primary, "#FF00FF");
        // Check default fallbacks for missing tokens
        assert_eq!(theme.tokens.ui.color_panel, "#161B22");
        assert_eq!(theme.tokens.ui.method_graphql, "#E30372");
        assert_eq!(theme.tokens.syntax.keyword, "#FF0000");
        assert_eq!(theme.tokens.syntax.comment, "#8B949E");
        assert_eq!(theme.version, "1.0.0");
        assert_eq!(theme.license, "");
        assert!(!theme.is_builtin);
    }

    #[test]
    fn test_theme_partial_deserialization_yaml() {
        let raw_yaml = r##"
id: minimal-yaml-theme
name: Minimal YAML
tokens:
  ui:
    colorBg: "#000000"
"##;

        let theme: Theme =
            serde_yaml::from_str(raw_yaml).expect("should deserialize partial YAML theme");
        assert_eq!(theme.id, "minimal-yaml-theme");
        assert_eq!(theme.tokens.ui.color_bg, "#000000");
        assert_eq!(theme.tokens.ui.color_panel, "#161B22");
        assert_eq!(theme.tokens.syntax.keyword, "#FF7B72");
    }
}
