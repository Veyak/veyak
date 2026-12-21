//! Local loopback server for the OAuth2/PKCE browser sign-in flow.
//!
//! Drop-in replacement for the `@fabianlars/tauri-plugin-oauth` runtime the
//! React/Tauri shell used (`start({ ports: […] })` + `onUrl` + `cancel`):
//! the core binds a plain HTTP listener on 127.0.0.1, captures the first GET
//! request as the OAuth redirect, replies with a "you may close this tab"
//! page, and hands the full callback URL to whichever side is waiting.

use std::net::Ipv4Addr;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use tokio::sync::oneshot;
use tokio::task::JoinHandle;

use veyak_error::{AppError, AppResult};

/// Ports the desktop shell historically used for the loopback listener and
/// has allow-listed as Auth0 callback URLs.
pub const CALLBACK_PORT_CANDIDATES: [u16; 3] = [19990, 19991, 19992];

/// Info about a started loopback server.
#[derive(Clone, Debug, serde::Serialize)]
pub struct OAuthServerInfo {
    /// The port that was actually bound.
    pub port: u16,
    /// Redirect URI to hand to the provider, e.g. `http://127.0.0.1:19990`.
    pub redirect_uri: String,
}

/// A running loopback server instance.
pub struct OAuthServer {
    pub info: OAuthServerInfo,
    rx: Option<oneshot::Receiver<String>>,
    task: JoinHandle<()>,
}

impl OAuthServer {
    /// Resolve with the full callback URL once the browser hits the listener.
    /// Can only be awaited once per server instance.
    pub async fn wait_for_callback(&mut self) -> AppResult<String> {
        let rx = self
            .rx
            .take()
            .ok_or_else(|| AppError::Invalid("callback already awaited".into()))?;
        rx.await
            .map_err(|_| AppError::Other("loopback server stopped before callback".into()))
    }

    /// Shut the loopback server down (equivalent of the plugin's `cancel`).
    pub fn cancel(self) {
        self.task.abort();
    }
}

/// Bind the first available candidate port and spawn the listener task.
pub async fn start_server(ports: &[u16]) -> AppResult<OAuthServer> {
    let mut listener = None;
    for &port in ports {
        match TcpListener::bind((Ipv4Addr::LOCALHOST, port)).await {
            Ok(l) => {
                listener = Some(l);
                break;
            }
            Err(err) => log::debug!("oauth loopback: port {port} unavailable: {err}"),
        }
    }
    let listener = listener.ok_or_else(|| {
        AppError::Other(format!(
            "could not bind any OAuth callback port ({:?})",
            ports
        ))
    })?;
    let port = listener.local_addr()?.port();

    let (tx, rx) = oneshot::channel::<String>();
    let task = tokio::spawn(async move {
        let mut tx = Some(tx);
        loop {
            match listener.accept().await {
                Ok((socket, _peer)) => handle_connection(socket, &mut tx, port).await,
                Err(err) => {
                    log::error!("oauth loopback accept failed: {err}");
                    break;
                }
            }
        }
    });

    Ok(OAuthServer {
        info: OAuthServerInfo {
            port,
            redirect_uri: format!("http://127.0.0.1:{port}"),
        },
        rx: Some(rx),
        task,
    })
}

async fn handle_connection(
    mut socket: tokio::net::TcpStream,
    tx: &mut Option<oneshot::Sender<String>>,
    port: u16,
) {
    let mut buf = [0u8; 16384];
    let n = match socket.read(&mut buf).await {
        Ok(n) => n,
        Err(_) => return,
    };
    let request = String::from_utf8_lossy(&buf[..n]);
    let first_line = match request.lines().next() {
        Some(l) => l,
        None => return,
    };

    // "GET /?code=…&state=… HTTP/1.1"
    let mut parts = first_line.split_whitespace();
    let _method = parts.next();
    let path_and_query = parts.next().unwrap_or("/");

    let (status, body): (&str, &str) = if first_line.starts_with("GET ") {
        if let Some(sender) = tx.take() {
            let callback_url = format!("http://127.0.0.1:{port}{path_and_query}");
            let _ = sender.send(callback_url);
            (
                "200 OK",
                "<!doctype html><html><head><meta charset=\"utf-8\"><title>Signed in</title></head><body style=\"font-family:system-ui;padding:3rem;text-align:center\"><h2>Signed in — you may close this tab and return to Veyak.</h2></body></html>",
            )
        } else {
            (
                "200 OK",
                "<!doctype html><html><body style=\"font-family:system-ui;padding:3rem;text-align:center\"><h2>Sign-in already completed — you may close this tab.</h2></body></html>",
            )
        }
    } else {
        ("405 Method Not Allowed", "")
    };

    let response = format!(
        "HTTP/1.1 {status}\r\ncontent-type: text/html; charset=utf-8\r\ncontent-length: {}\r\nconnection: close\r\n\r\n{body}",
        body.len(),
    );
    let _ = socket.write_all(response.as_bytes()).await;
    let _ = socket.flush().await;
}

// ---------------------------------------------------------------------------
// CoreState-backed API (what the Flutter bridge will call)
// ---------------------------------------------------------------------------

use crate::state::CoreState;

/// Start (or restart) the OAuth loopback server using the historic port
/// candidates — see [`CALLBACK_PORT_CANDIDATES`]. Any in-flight server is
/// cancelled first, matching "one login at a time" semantics.
pub async fn oauth_start_server(
    state: &CoreState,
    ports: Option<Vec<u16>>,
) -> AppResult<OAuthServerInfo> {
    {
        let mut guard = state.oauth_server.lock().await;
        if let Some(old) = guard.take() {
            old.cancel();
        }
    }
    let candidates = ports.unwrap_or_else(|| CALLBACK_PORT_CANDIDATES.to_vec());
    let server = start_server(&candidates).await?;
    let info = server.info.clone();
    *state.oauth_server.lock().await = Some(server);
    Ok(info)
}

/// Resolve with the callback URL (the equivalent of the plugin's `onUrl`).
pub async fn oauth_wait_redirect_uri(state: &CoreState) -> AppResult<String> {
    let mut server = state
        .oauth_server
        .lock()
        .await
        .take()
        .ok_or_else(|| AppError::Invalid("no active OAuth server".into()))?;
    let result = server.wait_for_callback().await;
    // Put the server back so `oauth_cancel_server` can abort the accept loop
    // (it keeps answering "already completed" until cancelled).
    *state.oauth_server.lock().await = Some(server);
    result
}

/// Shut the active loopback server down (the equivalent of the plugin's
/// `cancel`). No-op when nothing is running.
pub async fn oauth_cancel_server(state: &CoreState) -> AppResult<()> {
    if let Some(server) = state.oauth_server.lock().await.take() {
        server.cancel();
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn captures_first_get_as_callback_url() {
        let server = start_server(&[0, 19990, 19991, 19992])
            .await
            .expect("bind loopback");
        assert_eq!(
            server.info.redirect_uri,
            format!("http://127.0.0.1:{}", server.info.port)
        );

        let client = reqwest::get(format!(
            "http://127.0.0.1:{}/?code=abc&state=xyz",
            server.info.port
        ))
        .await
        .expect("GET loopback");
        assert!(client.status().is_success());
        assert!(client.text().await.unwrap().contains("you may close"));

        let mut server = server; // need mutable for wait_for_callback
        let url = server
            .wait_for_callback()
            .await
            .expect("callback delivered");
        assert!(url.contains("code=abc"));
        assert!(url.contains("state=xyz"));
        server.cancel();
    }
}
