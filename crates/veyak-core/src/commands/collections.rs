use veyak_error::AppResult;

use crate::state::CoreState;
use veyak_models::{AdditionType, ApiRequest, Collection, CollectionTree, Folder, RequestItem};

pub async fn get_addition_types() -> AppResult<Vec<AdditionType>> {
    Ok(vec![
        AdditionType {
            id: "request".into(),
            label: "Add HTTP Request".into(),
            icon: "FilePlus".into(),
        },
        AdditionType {
            id: "ws".into(),
            label: "Add WebSocket".into(),
            icon: "FilePlus".into(),
        },
        AdditionType {
            id: "grpc".into(),
            label: "Add gRPC Request".into(),
            icon: "FilePlus".into(),
        },
        AdditionType {
            id: "graphql".into(),
            label: "Add GraphQL Request".into(),
            icon: "FilePlus".into(),
        },
        AdditionType {
            id: "folder".into(),
            label: "Add Folder".into(),
            icon: "FolderPlus".into(),
        },
    ])
}

pub async fn list_collections(
    state: &CoreState,
    workspaceid: String,
) -> AppResult<Vec<Collection>> {
    crate::db::collections::list_collections(&state.data_dir, &workspaceid)
}

pub async fn get_collection_tree(
    state: &CoreState,
    workspaceid: String,
    collectionid: String,
) -> AppResult<CollectionTree> {
    crate::db::collections::get_collection_tree(&state.data_dir, &workspaceid, &collectionid)
}

pub async fn get_collection_trees(
    state: &CoreState,
    workspaceid: String,
) -> AppResult<Vec<CollectionTree>> {
    crate::db::collections::get_collection_trees(&state.data_dir, &workspaceid)
}

pub async fn create_collection(
    state: &CoreState,
    workspaceid: String,
    name: String,
) -> AppResult<Collection> {
    log::info!(
        "Creating collection '{}' in workspace '{}'",
        name,
        workspaceid
    );
    crate::db::collections::create_collection(&state.data_dir, &workspaceid, &name)
}

pub async fn rename_collection(
    state: &CoreState,
    collectionid: String,
    name: String,
) -> AppResult<()> {
    crate::db::collections::rename_collection(&state.data_dir, &collectionid, &name)
}

pub async fn delete_collection(state: &CoreState, collectionid: String) -> AppResult<()> {
    crate::db::collections::delete_collection(&state.data_dir, &collectionid)
}

pub async fn clone_collection(state: &CoreState, collectionid: String) -> AppResult<Collection> {
    crate::db::collections::clone_collection(&state.data_dir, &collectionid)
}

pub async fn create_folder(
    state: &CoreState,
    collectionid: String,
    parentfolderid: Option<String>,
    name: String,
) -> AppResult<Folder> {
    log::info!("Creating folder '{}' in workspace '{}'", name, collectionid);
    // parentfolderid: Option<&str>
    crate::db::collections::create_folder(
        &state.data_dir,
        &collectionid,
        parentfolderid.as_deref(),
        &name,
    )
}

pub async fn delete_folder(state: &CoreState, folderid: String) -> AppResult<()> {
    crate::db::collections::delete_folder(&state.data_dir, &folderid)
}

pub async fn rename_folder(
    state: &CoreState,
    collectionid: String,
    folderid: String,
    name: String,
) -> AppResult<()> {
    crate::db::collections::rename_folder(&state.data_dir, &collectionid, &folderid, &name)
}

pub async fn get_request(state: &CoreState, requestid: String) -> AppResult<RequestItem> {
    crate::db::collections::get_request(&state.data_dir, &requestid)
}

pub async fn create_request(
    state: &CoreState,
    collectionid: String,
    folderid: Option<String>,
    name: String,
    reqtype: String,
) -> AppResult<RequestItem> {
    let request_item: RequestItem = match reqtype.to_lowercase().as_str() {
        "grpc" => {
            let req = crate::db::collections::create_grpc_request(
                &state.data_dir,
                &collectionid,
                folderid.as_deref(),
                &name,
            )?;
            RequestItem::Grpc(req)
        }
        "graphql" => {
            let req = crate::db::collections::create_graphql_request(
                &state.data_dir,
                &collectionid,
                folderid.as_deref(),
                &name,
            )?;
            RequestItem::GraphQL(req)
        }
        "rest" => {
            let req = crate::db::collections::create_request(
                &state.data_dir,
                &collectionid,
                folderid.as_deref(),
                &name,
            )?;
            RequestItem::Http(req)
        }
        "ws" => {
            let req = crate::db::collections::create_ws_request(
                &state.data_dir,
                &collectionid,
                folderid.as_deref(),
                &name,
            )?;
            RequestItem::Http(req)
        }
        _ => {
            let req = crate::db::collections::create_request(
                &state.data_dir,
                &collectionid,
                folderid.as_deref(),
                &name,
            )?;
            RequestItem::Http(req)
        }
    };
    Ok(request_item)
}

pub async fn create_ws_request(
    state: &CoreState,
    collectionid: String,
    folderid: Option<String>,
    name: String,
) -> AppResult<ApiRequest> {
    crate::db::collections::create_ws_request(
        &state.data_dir,
        &collectionid,
        folderid.as_deref(),
        &name,
    )
}

pub async fn delete_request(state: &CoreState, requestid: String) -> AppResult<()> {
    crate::db::collections::delete_request(&state.data_dir, &requestid)
}

pub async fn rename_request(state: &CoreState, requestid: String, name: String) -> AppResult<()> {
    crate::db::collections::rename_request(&state.data_dir, &requestid, &name)
}

pub async fn duplicate_request(state: &CoreState, requestid: String) -> AppResult<RequestItem> {
    crate::db::collections::duplicate_request(&state.data_dir, &requestid)
}

/// Saves a request and marks it as the active request.
///
/// # Examples
///
/// ```ignore
/// save_request(state, request).await?;
/// ```
pub async fn save_request(state: &CoreState, request: RequestItem) -> AppResult<()> {
    crate::db::collections::save_request(&state.data_dir, &request)?;
    crate::db::app_state::set_active_request(&state.data_dir, Some(&request.id()))?;
    Ok(())
}

pub async fn set_active_collection(
    state: &CoreState,
    collectionid: Option<String>,
) -> AppResult<()> {
    crate::db::app_state::set_active_collection(&state.data_dir, collectionid.as_deref())
}

pub async fn move_item(
    state: &CoreState,
    requestid: String,
    itemtype: String,
    target_folder_id: Option<String>,
    new_sort_order: i64,
) -> AppResult<()> {
    match itemtype.as_str() {
        "request" => crate::db::collections::move_request(
            &state.data_dir,
            &requestid,
            target_folder_id.as_deref(),
            new_sort_order,
        ),
        "folder" => crate::db::collections::move_folder(
            &state.data_dir,
            &requestid,
            target_folder_id.as_deref(),
            new_sort_order,
        ),
        _ => Err(veyak_error::AppError::Invalid(format!(
            "Invalid item type: {}",
            itemtype
        ))),
    }
}
