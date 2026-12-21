use veyak_error::AppResult;
use veyak_models::{AppSettings, Theme};

use crate::state::CoreState;

pub async fn get_settings(state: &CoreState) -> AppResult<AppSettings> {
    crate::db::settings::get_settings(&state.data_dir)
}

pub async fn update_settings(state: &CoreState, settings: AppSettings) -> AppResult<()> {
    crate::db::settings::update_settings(&state.data_dir, &settings)
}

// themes
pub async fn list_themes(state: &CoreState) -> AppResult<Vec<Theme>> {
    crate::db::themes::list_themes(&state.data_dir)
}

pub async fn delete_theme(state: &CoreState, id: String) -> AppResult<()> {
    crate::db::themes::delete_theme(&state.data_dir, &id)
}

pub async fn set_active_theme(state: &CoreState, id: String) -> AppResult<()> {
    crate::db::app_state::set_active_theme(&state.data_dir, &id)
}

pub async fn fetch_theme_preview(id: String) -> AppResult<Theme> {
    crate::db::themes::fetch_theme_preview(&id).await
}

pub async fn install_theme(state: &CoreState, id: String) -> AppResult<Theme> {
    crate::db::themes::install_theme(&state.data_dir, &id).await
}

pub async fn save_theme(state: &CoreState, theme: Theme) -> AppResult<Theme> {
    crate::db::themes::save_theme(&state.data_dir, theme)
}
