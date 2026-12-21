use crate::state::CoreState;
use veyak_error::AppResult;
use veyak_models::HistoryEntry;

pub async fn list_history(state: &CoreState, limit: i64) -> AppResult<Vec<HistoryEntry>> {
    crate::db::history::list_history(&state.data_dir, limit)
}

pub async fn list_request_history(
    state: &CoreState,
    request_id: String,
    limit: i64,
) -> AppResult<Vec<HistoryEntry>> {
    crate::db::history::list_request_history(&state.data_dir, &request_id, limit)
}

pub async fn clear_history(state: &CoreState) -> AppResult<()> {
    crate::db::history::clear_history(&state.data_dir)
}

pub async fn clear_request_history(state: &CoreState, request_id: String) -> AppResult<()> {
    crate::db::history::clear_request_history(&state.data_dir, &request_id)
}

pub async fn delete_history_entry(state: &CoreState, id: String) -> AppResult<()> {
    crate::db::history::delete_entry(&state.data_dir, &id)
}
