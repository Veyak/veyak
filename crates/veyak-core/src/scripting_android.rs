//! Android stub for the scripting engine.
//!
//! The desktop engine uses QuickJS (`rquickjs`) plus host runners
//! (`python3`, `go`, `cargo`) — none of which exist on Android. Scripts are
//! silently skipped on mobile; requests still execute normally.

use std::collections::HashMap;

use veyak_error::AppResult;
use veyak_models::{ApiRequest, ApiResponse, ScriptTestResult};

#[derive(Debug, Default, Clone)]
pub struct ScriptResult {
    pub env_updates: HashMap<String, String>,
    pub console_output: Vec<String>,
    pub test_results: Vec<ScriptTestResult>,
}

pub fn run_pre_request_script(
    request: ApiRequest,
    _env_vars: &HashMap<String, String>,
) -> AppResult<(ApiRequest, ScriptResult)> {
    Ok((request, ScriptResult::default()))
}

pub fn run_post_request_script(
    _request: &ApiRequest,
    _response: &ApiResponse,
    _env_vars: &HashMap<String, String>,
) -> AppResult<ScriptResult> {
    Ok(ScriptResult::default())
}
