//! Process bootstrap for the Flutter app.

use veyak_core::CoreState;

/// Initialise the core. Without `data_dir` the OS app-data location for
/// `com.iamdhakrey.veyak` is used — identical to the legacy Tauri build.
pub async fn core_init(data_dir: Option<String>) -> Result<(), String> {
    let core = match data_dir {
        Some(dir) => CoreState::init_at(dir.into()),
        None => CoreState::init_default(),
    }
    .map_err(|e| e.to_string())?;
    crate::install_core(core)?;

    // Start the embedded MCP server if the saved settings enable it.
    if let Ok(settings) =
        veyak_core::commands::settings::get_settings(crate::core()).await
    {
        veyak_core::mcp::sync_with_settings(crate::core(), &settings).await;
    }
    Ok(())
}
