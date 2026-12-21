//! OAuth loopback server lifecycle for the Auth0/PKCE desktop flow.

/// Start the loopback listener (ports default to the Auth0-allow-listed
/// candidates 19990-19992) and return the redirect URI to pass to
/// `auth_start_login`.
pub async fn oauth_start_server(ports: Option<Vec<u16>>) -> Result<String, String> {
    let info = veyak_core::oauth::oauth_start_server(crate::core(), ports)
        .await
        .map_err(|e| e.to_string())?;
    Ok(info.redirect_uri)
}

/// Resolve with the callback URL once the provider redirects the browser.
pub async fn oauth_wait_redirect_uri() -> Result<String, String> {
    veyak_core::oauth::oauth_wait_redirect_uri(crate::core())
        .await
        .map_err(|e| e.to_string())
}

/// Shut the loopback server down; safe to call when nothing is running.
pub async fn oauth_cancel_server() -> Result<(), String> {
    veyak_core::oauth::oauth_cancel_server(crate::core())
        .await
        .map_err(|e| e.to_string())
}
