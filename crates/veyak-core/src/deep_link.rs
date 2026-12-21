//! `veyak://` deep-link parsing — currently only theme installs.
//!
//! Mirrors the logic the Tauri shell ran in `handle_deep_link` (src-tauri
//! lib.rs): parse the URL, recognise `veyak://theme/install?theme_id=…` (plus
//! historic variants), pre-fetch a preview from the theme registry, and hand
//! the result to the shell for user confirmation.

use serde::Serialize;
use url::Url;

use veyak_models::Theme;

/// Payload for the `deep-link://theme-install` event.
#[derive(Clone, Debug, Serialize)]
pub struct ThemeDeepLink {
    pub id: String,
    pub theme: Option<Theme>,
}

/// Parse a deep-link URL and, if it is a theme-install link, fetch the
/// theme preview. Returns `None` for unknown or invalid links.
pub async fn parse_theme_link(raw_url: &str) -> Option<ThemeDeepLink> {
    let clean_url = raw_url.trim_matches(|c| c == '\'' || c == '"').trim();
    let parsed = match Url::parse(clean_url) {
        Ok(u) => u,
        Err(e) => {
            log::warn!("Failed to parse deep link URL '{}': {}", clean_url, e);
            return None;
        }
    };

    log::info!("Handling deep link: {parsed}");
    if !parsed.scheme().eq_ignore_ascii_case("veyak") {
        return None;
    }

    let is_theme_install = (parsed.domain() == Some("theme")
        || parsed.host_str() == Some("theme")
        || parsed.path().starts_with("/theme"))
        && (parsed.path() == "/install"
            || parsed.path().ends_with("/install")
            || parsed.host_str() == Some("theme"));

    if !is_theme_install {
        return None;
    }

    let mut theme_id = String::new();
    for (key, value) in parsed.query_pairs() {
        match key.as_ref() {
            "theme_id" | "id" => theme_id = value.to_string(),
            _ => {}
        }
    }

    if theme_id.is_empty() {
        log::warn!("Theme install deep-link missing theme_id/id parameter: {clean_url}");
        return None;
    }

    // Pre-fetch theme preview from registry if reachable; install still goes
    // through the explicit user-confirmation dialog in the UI.
    let theme = crate::db::themes::fetch_theme_preview(&theme_id).await.ok();
    Some(ThemeDeepLink {
        id: theme_id,
        theme,
    })
}
