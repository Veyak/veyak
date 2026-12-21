//! Bridge-level DTOs re-exporting opaque model structs in a shape FRB will
//! translate into fully transparent Dart classes.
//!
//! `veyak-models` types like `ApiResponse` pick a set of field patterns
//! (`Option<Vec<T>>`, nested maps + per-field serde defaults) that FRB
//! auto-opaques. Copying the fields into a bridge-local type is a cheap,
//! scheduled-for-cleanup workaround; the JSON shape is unchanged, so the
//! React shell and Flutter UI share wire format.

use flutter_rust_bridge::frb;
use veyak_models::{CookieRow, ScriptTestResult};

/// Response of an executed HTTP request (`ApiResponse` copy).
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
#[frb(non_opaque)]
pub struct ApiResponseDto {
    pub status: u16,
    pub status_text: String,
    pub time_ms: u64,
    pub size_bytes: u64,
    pub headers: Vec<(String, String)>,
    pub cookies: Vec<CookieRow>,
    pub body: String,
    pub console_output: Option<Vec<String>>,
    pub test_results: Option<Vec<ScriptTestResult>>,
    pub env_updates: Option<Vec<(String, String)>>,
}

impl From<veyak_models::ApiResponse> for ApiResponseDto {
    fn from(r: veyak_models::ApiResponse) -> Self {
        Self {
            status: r.status,
            status_text: r.status_text,
            time_ms: r.time_ms,
            size_bytes: r.size_bytes,
            headers: r.headers.into_iter().collect(),
            cookies: r.cookies,
            body: r.body,
            console_output: r.console_output,
            test_results: r.test_results,
            env_updates: r
                .env_updates
                .map(|m| m.into_iter().collect()),
        }
    }
}

/// Response of a GraphQL request (`GraphQlResponse` copy).
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
#[frb(non_opaque)]
pub struct GraphQlResponseDto {
    pub status: u16,
    pub status_text: String,
    pub time_ms: u64,
    pub size_bytes: u64,
    pub headers: Vec<(String, String)>,
    pub data: Option<String>,
    pub errors: Option<String>,
    pub extensions: Option<String>,
}

impl From<veyak_models::GraphQlResponse> for GraphQlResponseDto {
    fn from(r: veyak_models::GraphQlResponse) -> Self {
        Self {
            status: r.status,
            status_text: r.status_text,
            time_ms: r.time_ms,
            size_bytes: r.size_bytes,
            headers: r.headers.into_iter().collect(),
            data: r.data,
            errors: r.errors,
            extensions: r.extensions,
        }
    }
}

/// Response of a gRPC call (`GrpcResponse` copy).
#[derive(Clone, Debug, serde::Serialize, serde::Deserialize)]
#[frb(non_opaque)]
pub struct GrpcResponseDto {
    pub status: u16,
    pub status_text: String,
    pub time_ms: u64,
    pub size_bytes: u64,
    pub metadata: Vec<(String, String)>,
    pub message: String,
}

impl From<veyak_models::GrpcResponse> for GrpcResponseDto {
    fn from(r: veyak_models::GrpcResponse) -> Self {
        Self {
            status: r.status,
            status_text: r.status_text,
            time_ms: r.time_ms,
            size_bytes: r.size_bytes,
            metadata: r.metadata.into_iter().collect(),
            message: r.message,
        }
    }
}
