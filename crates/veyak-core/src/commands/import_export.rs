use veyak_error::AppResult;
use veyak_models::{ExportFormat, ImportFormat, ImportSummary};

use crate::state::CoreState;

pub async fn import_data(
    state: &CoreState,
    workspaceid: String,
    target_collection_id: Option<String>,
    content: String,
    format: Option<ImportFormat>,
) -> AppResult<ImportSummary> {
    let format = format.unwrap_or(ImportFormat::Auto);
    veyak_import_export::import_data(
        &state.data_dir,
        &workspaceid,
        target_collection_id.as_deref(),
        &content,
        format,
    )
}

pub async fn import_file(
    state: &CoreState,
    workspaceid: String,
    target_collection_id: Option<String>,
    file_path: String,
    format: Option<ImportFormat>,
) -> AppResult<ImportSummary> {
    let format = format.unwrap_or(ImportFormat::Auto);
    veyak_import_export::import_file(
        &state.data_dir,
        &workspaceid,
        target_collection_id.as_deref(),
        &file_path,
        format,
    )
}

pub async fn detect_import_format(content: String) -> AppResult<ImportFormat> {
    Ok(veyak_import_export::detect_format(&content))
}

pub async fn export_collection(
    state: &CoreState,
    workspaceid: String,
    collectionid: String,
    format: ExportFormat,
) -> AppResult<String> {
    veyak_import_export::export_collection(&state.data_dir, &workspaceid, &collectionid, format)
}

pub async fn export_workspace(
    state: &CoreState,
    workspaceid: String,
    format: ExportFormat,
) -> AppResult<String> {
    veyak_import_export::export_workspace(&state.data_dir, &workspaceid, format)
}

pub async fn export_environment(
    state: &CoreState,
    workspaceid: String,
    environmentid: String,
    format: ExportFormat,
) -> AppResult<String> {
    veyak_import_export::export_environment(&state.data_dir, &workspaceid, &environmentid, format)
}

/// Save text content to an absolute path, creating parent directories.
/// Used by the response-body download (ported from the Tauri shell).
pub async fn save_file_to_disk(file_path: String, content: String) -> AppResult<()> {
    let path = std::path::Path::new(&file_path);
    if let Some(parent) = path.parent() {
        if !parent.as_os_str().is_empty() {
            std::fs::create_dir_all(parent)?;
        }
    }
    std::fs::write(path, content.as_bytes())?;
    Ok(())
}
