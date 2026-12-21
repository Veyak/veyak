//! `veyak://` deep-link handling for the Flutter shell (via app_links).

use veyak_models::Theme;

/// A theme-install deep link: registry id plus (when reachable) the
/// already-fetched preview.
#[derive(Clone, Debug)]
pub struct ThemeDeepLinkDto {
    pub id: String,
    pub theme: Option<Theme>,
}

/// Parse a raw URL; returns `Some` only when it is a theme-install link.
pub async fn parse_theme_link(raw_url: String) -> Option<ThemeDeepLinkDto> {
    veyak_core::deep_link::parse_theme_link(&raw_url)
        .await
        .map(|link| ThemeDeepLinkDto {
            id: link.id,
            theme: link.theme,
        })
}
