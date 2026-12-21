//! FRB-visible command wrappers, generated from the veyak-core
//! command set by `scripts/gen_bridge.py`.  Do not hand-edit;
//! hand-written extras live in sibling modules (`api/init.rs`, …).

#![allow(unused_imports)]
#[allow(unused_imports)]
pub use std::collections::BTreeMap;
pub use veyak_import_export::*;
pub use veyak_models::*;

// veyak_core::commands::collections::list_collections
pub async fn list_collections(workspaceid: String) -> Result<Vec<Collection>, String> {
    veyak_core::commands::collections::list_collections(crate::core(), workspaceid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::get_collection_tree
pub async fn get_collection_tree(
    workspaceid: String,
    collectionid: String,
) -> Result<CollectionTree, String> {
    veyak_core::commands::collections::get_collection_tree(crate::core(), workspaceid, collectionid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::get_collection_trees
pub async fn get_collection_trees(workspaceid: String) -> Result<Vec<CollectionTree>, String> {
    veyak_core::commands::collections::get_collection_trees(crate::core(), workspaceid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::create_collection
pub async fn create_collection(workspaceid: String, name: String) -> Result<Collection, String> {
    veyak_core::commands::collections::create_collection(crate::core(), workspaceid, name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::rename_collection
pub async fn rename_collection(collectionid: String, name: String) -> Result<(), String> {
    veyak_core::commands::collections::rename_collection(crate::core(), collectionid, name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::delete_collection
pub async fn delete_collection(collectionid: String) -> Result<(), String> {
    veyak_core::commands::collections::delete_collection(crate::core(), collectionid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::clone_collection
pub async fn clone_collection(collectionid: String) -> Result<Collection, String> {
    veyak_core::commands::collections::clone_collection(crate::core(), collectionid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::create_folder
pub async fn create_folder(
    collectionid: String,
    parentfolderid: Option<String>,
    name: String,
) -> Result<Folder, String> {
    veyak_core::commands::collections::create_folder(
        crate::core(),
        collectionid,
        parentfolderid,
        name,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::delete_folder
pub async fn delete_folder(folderid: String) -> Result<(), String> {
    veyak_core::commands::collections::delete_folder(crate::core(), folderid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::rename_folder
pub async fn rename_folder(
    collectionid: String,
    folderid: String,
    name: String,
) -> Result<(), String> {
    veyak_core::commands::collections::rename_folder(crate::core(), collectionid, folderid, name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::get_request
pub async fn get_request(requestid: String) -> Result<RequestItem, String> {
    veyak_core::commands::collections::get_request(crate::core(), requestid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::create_request
pub async fn create_request(
    collectionid: String,
    folderid: Option<String>,
    name: String,
    reqtype: String,
) -> Result<RequestItem, String> {
    veyak_core::commands::collections::create_request(
        crate::core(),
        collectionid,
        folderid,
        name,
        reqtype,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::create_ws_request
pub async fn create_ws_request(
    collectionid: String,
    folderid: Option<String>,
    name: String,
) -> Result<ApiRequest, String> {
    veyak_core::commands::collections::create_ws_request(
        crate::core(),
        collectionid,
        folderid,
        name,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::delete_request
pub async fn delete_request(requestid: String) -> Result<(), String> {
    veyak_core::commands::collections::delete_request(crate::core(), requestid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::rename_request
pub async fn rename_request(requestid: String, name: String) -> Result<(), String> {
    veyak_core::commands::collections::rename_request(crate::core(), requestid, name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::duplicate_request
pub async fn duplicate_request(requestid: String) -> Result<RequestItem, String> {
    veyak_core::commands::collections::duplicate_request(crate::core(), requestid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::save_request
pub async fn save_request(request: RequestItem) -> Result<(), String> {
    veyak_core::commands::collections::save_request(crate::core(), request)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::set_active_collection
pub async fn set_active_collection(collectionid: Option<String>) -> Result<(), String> {
    veyak_core::commands::collections::set_active_collection(crate::core(), collectionid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::move_item
pub async fn move_item(
    requestid: String,
    itemtype: String,
    target_folder_id: Option<String>,
    new_sort_order: i64,
) -> Result<(), String> {
    veyak_core::commands::collections::move_item(
        crate::core(),
        requestid,
        itemtype,
        target_folder_id,
        new_sort_order,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::list_environments
pub async fn list_environments(
    workspaceid: Option<String>,
    collectionid: Option<String>,
) -> Result<Vec<EnvironmentWithVariables>, String> {
    veyak_core::commands::environments::list_environments(crate::core(), workspaceid, collectionid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::list_variables
pub async fn list_variables(
    workspaceid: Option<String>,
    collectionid: Option<String>,
    environmentid: String,
) -> Result<Vec<EnvironmentVariable>, String> {
    veyak_core::commands::environments::list_variables(
        crate::core(),
        workspaceid,
        collectionid,
        environmentid,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::create_environment
pub async fn create_environment(
    workspaceid: Option<String>,
    collectionid: String,
    name: String,
) -> Result<Environment, String> {
    veyak_core::commands::environments::create_environment(
        crate::core(),
        workspaceid,
        collectionid,
        name,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::rename_environment
pub async fn rename_environment(environmentid: String, name: String) -> Result<(), String> {
    veyak_core::commands::environments::rename_environment(crate::core(), environmentid, name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::delete_environment
pub async fn delete_environment(environmentid: String) -> Result<(), String> {
    veyak_core::commands::environments::delete_environment(crate::core(), environmentid)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::replace_variables
pub async fn replace_variables(
    environmentid: String,
    variables: Vec<EnvironmentVariable>,
) -> Result<(), String> {
    veyak_core::commands::environments::replace_variables(crate::core(), environmentid, variables)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::set_active_environment
pub async fn set_active_environment(
    collectionid: Option<String>,
    environmentid: Option<String>,
) -> Result<(), String> {
    veyak_core::commands::environments::set_active_environment(
        crate::core(),
        collectionid,
        environmentid,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::environments::set_env_variable
pub async fn set_env_variable(
    environmentid: String,
    key: String,
    value: String,
) -> Result<(), String> {
    veyak_core::commands::environments::set_env_variable(crate::core(), environmentid, key, value)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::list_workspaces
pub async fn list_workspaces() -> Result<Vec<Workspace>, String> {
    veyak_core::commands::workspaces::list_workspaces(crate::core())
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::create_workspace
pub async fn create_workspace(name: String) -> Result<Workspace, String> {
    veyak_core::commands::workspaces::create_workspace(crate::core(), name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::rename_workspace
pub async fn rename_workspace(id: String, name: String) -> Result<(), String> {
    veyak_core::commands::workspaces::rename_workspace(crate::core(), id, name)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::delete_workspace
pub async fn delete_workspace(id: String) -> Result<(), String> {
    veyak_core::commands::workspaces::delete_workspace(crate::core(), id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::set_active_workspace
pub async fn set_active_workspace(id: String) -> Result<(), String> {
    veyak_core::commands::workspaces::set_active_workspace(crate::core(), id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::get_active_state
pub async fn get_active_state() -> Result<Option<Workspace>, String> {
    veyak_core::commands::workspaces::get_active_state(crate::core())
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::workspaces::get_active_state_full
pub async fn get_active_state_full() -> Result<ActiveState, String> {
    veyak_core::commands::workspaces::get_active_state_full(crate::core())
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::get_settings
pub async fn get_settings() -> Result<AppSettings, String> {
    veyak_core::commands::settings::get_settings(crate::core())
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::update_settings
pub async fn update_settings(settings: AppSettings) -> Result<(), String> {
    veyak_core::commands::settings::update_settings(crate::core(), settings.clone())
        .await
        .map_err(|e| e.to_string())?;
    // Start/stop/restart the embedded MCP server to match the new settings.
    veyak_core::mcp::sync_with_settings(crate::core(), &settings).await;
    Ok(())
}

// veyak_core::commands::settings::list_themes
pub async fn list_themes() -> Result<Vec<Theme>, String> {
    veyak_core::commands::settings::list_themes(crate::core())
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::delete_theme
pub async fn delete_theme(id: String) -> Result<(), String> {
    veyak_core::commands::settings::delete_theme(crate::core(), id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::set_active_theme
pub async fn set_active_theme(id: String) -> Result<(), String> {
    veyak_core::commands::settings::set_active_theme(crate::core(), id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::install_theme
pub async fn install_theme(id: String) -> Result<Theme, String> {
    veyak_core::commands::settings::install_theme(crate::core(), id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::save_theme
pub async fn save_theme(theme: Theme) -> Result<Theme, String> {
    veyak_core::commands::settings::save_theme(crate::core(), theme)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::history::list_history
pub async fn list_history(limit: i64) -> Result<Vec<HistoryEntry>, String> {
    veyak_core::commands::history::list_history(crate::core(), limit)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::history::list_request_history
pub async fn list_request_history(
    request_id: String,
    limit: i64,
) -> Result<Vec<HistoryEntry>, String> {
    veyak_core::commands::history::list_request_history(crate::core(), request_id, limit)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::history::clear_history
pub async fn clear_history() -> Result<(), String> {
    veyak_core::commands::history::clear_history(crate::core())
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::history::clear_request_history
pub async fn clear_request_history(request_id: String) -> Result<(), String> {
    veyak_core::commands::history::clear_request_history(crate::core(), request_id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::history::delete_history_entry
pub async fn delete_history_entry(id: String) -> Result<(), String> {
    veyak_core::commands::history::delete_history_entry(crate::core(), id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::auth_start_login
pub async fn auth_start_login(loopback_uri: String) -> Result<String, String> {
    veyak_core::commands::auth::auth_start_login(crate::core(), loopback_uri)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::auth_handle_callback
pub async fn auth_handle_callback(callback_url: String) -> Result<AuthState, String> {
    veyak_core::commands::auth::auth_handle_callback(crate::core(), callback_url)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::graphql::graphql_introspect
pub async fn graphql_introspect(
    url: String,
    headers: Vec<KeyValueRow>,
    auth: Option<AuthConfig>,
) -> Result<GraphQlSchema, String> {
    veyak_core::commands::graphql::graphql_introspect(crate::core(), url, headers, auth)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::graphql::graphql_execute
pub async fn graphql_execute(request: GraphQlRequest) -> Result<GraphQlResponse, String> {
    veyak_core::commands::graphql::graphql_execute(crate::core(), request)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::graphql::graphql_subscribe
pub async fn graphql_subscribe(request: GraphQlRequest) -> Result<String, String> {
    veyak_core::commands::graphql::graphql_subscribe(crate::core(), request)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::graphql::graphql_unsubscribe
pub async fn graphql_unsubscribe(connection_id: String) -> Result<(), String> {
    veyak_core::commands::graphql::graphql_unsubscribe(crate::core(), connection_id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::grpc::grpc_reflect
pub async fn grpc_reflect(address: String) -> Result<Vec<GrpcService>, String> {
    veyak_core::commands::grpc::grpc_reflect(crate::core(), address)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::grpc::grpc_parse_proto
pub async fn grpc_parse_proto(
    files: Vec<String>,
    include_dirs: Vec<String>,
) -> Result<Vec<GrpcService>, String> {
    veyak_core::commands::grpc::grpc_parse_proto(crate::core(), files, include_dirs)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::grpc::grpc_invoke
pub async fn grpc_invoke(request: GrpcRequest) -> Result<GrpcResponse, String> {
    veyak_core::commands::grpc::grpc_invoke(crate::core(), request)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::grpc::grpc_send_message
pub async fn grpc_send_message(connection_id: String, message: String) -> Result<(), String> {
    veyak_core::commands::grpc::grpc_send_message(crate::core(), connection_id, message)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::grpc::grpc_cancel
pub async fn grpc_cancel(connection_id: String) -> Result<(), String> {
    veyak_core::commands::grpc::grpc_cancel(crate::core(), connection_id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::import_export::import_data
pub async fn import_data(
    workspaceid: String,
    target_collection_id: Option<String>,
    content: String,
    format: Option<ImportFormat>,
) -> Result<ImportSummary, String> {
    veyak_core::commands::import_export::import_data(
        crate::core(),
        workspaceid,
        target_collection_id,
        content,
        format,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::import_export::import_file
pub async fn import_file(
    workspaceid: String,
    target_collection_id: Option<String>,
    file_path: String,
    format: Option<ImportFormat>,
) -> Result<ImportSummary, String> {
    veyak_core::commands::import_export::import_file(
        crate::core(),
        workspaceid,
        target_collection_id,
        file_path,
        format,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::import_export::export_collection
pub async fn export_collection(
    workspaceid: String,
    collectionid: String,
    format: ExportFormat,
) -> Result<String, String> {
    veyak_core::commands::import_export::export_collection(
        crate::core(),
        workspaceid,
        collectionid,
        format,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::commands::import_export::export_workspace
pub async fn export_workspace(workspaceid: String, format: ExportFormat) -> Result<String, String> {
    veyak_core::commands::import_export::export_workspace(crate::core(), workspaceid, format)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::import_export::export_environment
pub async fn export_environment(
    workspaceid: String,
    environmentid: String,
    format: ExportFormat,
) -> Result<String, String> {
    veyak_core::commands::import_export::export_environment(
        crate::core(),
        workspaceid,
        environmentid,
        format,
    )
    .await
    .map_err(|e| e.to_string())
}

// veyak_core::http::send_request
pub async fn send_request(request: ApiRequest) -> Result<ApiResponse, String> {
    veyak_core::http::send_request(crate::core(), request)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_connect
pub async fn ws_connect(url: String, headers: Vec<(String, String)>) -> Result<String, String> {
    veyak_core::ws::ws_connect(crate::core(), url, headers)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_send
pub async fn ws_send(connection_id: String, message: String) -> Result<(), String> {
    veyak_core::ws::ws_send(crate::core(), connection_id, message)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_disconnect
pub async fn ws_disconnect(connection_id: String) -> Result<(), String> {
    veyak_core::ws::ws_disconnect(crate::core(), connection_id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_list_saved_messages
pub async fn ws_list_saved_messages(request_id: String) -> Result<Vec<WsSavedMessage>, String> {
    veyak_core::ws::ws_list_saved_messages(crate::core(), request_id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_add_saved_message
pub async fn ws_add_saved_message(
    request_id: String,
    name: String,
    data: String,
) -> Result<WsSavedMessage, String> {
    veyak_core::ws::ws_add_saved_message(crate::core(), request_id, name, data)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_update_saved_message
pub async fn ws_update_saved_message(
    request_id: String,
    message: WsSavedMessage,
) -> Result<(), String> {
    veyak_core::ws::ws_update_saved_message(crate::core(), request_id, message)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::ws::ws_delete_saved_message
pub async fn ws_delete_saved_message(request_id: String, message_id: String) -> Result<(), String> {
    veyak_core::ws::ws_delete_saved_message(crate::core(), request_id, message_id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::collections::get_addition_types
pub async fn get_addition_types() -> Result<Vec<AdditionType>, String> {
    veyak_core::commands::collections::get_addition_types()
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::settings::fetch_theme_preview
pub async fn fetch_theme_preview(id: String) -> Result<Theme, String> {
    veyak_core::commands::settings::fetch_theme_preview(id)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::get_current_user
pub async fn get_current_user() -> Result<Option<User>, String> {
    veyak_core::commands::auth::get_current_user()
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::get_access_token
pub async fn get_access_token() -> Result<Option<String>, String> {
    veyak_core::commands::auth::get_access_token()
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::is_authenticated
pub async fn is_authenticated() -> Result<bool, String> {
    veyak_core::commands::auth::is_authenticated()
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::get_auth_state
pub async fn get_auth_state() -> Result<AuthState, String> {
    veyak_core::commands::auth::get_auth_state()
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::auth::auth_logout
pub async fn auth_logout() -> Result<String, String> {
    veyak_core::commands::auth::auth_logout()
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::import_export::detect_import_format
pub async fn detect_import_format(content: String) -> Result<ImportFormat, String> {
    veyak_core::commands::import_export::detect_import_format(content)
        .await
        .map_err(|e| e.to_string())
}

// veyak_core::commands::fonts::get_system_fonts
pub fn get_system_fonts() -> Result<Vec<String>, String> {
    veyak_core::commands::fonts::get_system_fonts()
}
