use crate::db::environments::{
    active_variable_map_for_collection, interpolate, interpolate_auth, interpolate_kv_rows,
};
use crate::events;
use crate::state::CoreState;
use std::collections::BTreeMap;
use std::time::Instant;
use tokio_util::sync::CancellationToken;
use uuid::Uuid;
use veyak_error::AppResult;
use veyak_grpc::client::{
    descriptor_pool_to_services, find_method_descriptor, invoke_unary, start_grpc_stream,
    StreamEvent,
};
use veyak_grpc::manager::GrpcActiveStream;
use veyak_models::{
    ApiKeyTarget, AuthConfig, AuthType, GrpcRequest, GrpcResponse, GrpcService, GrpcStreamEvent,
};

fn apply_auth_metadata(auth: &AuthConfig, metadata: &mut BTreeMap<String, String>) {
    let has_key = |map: &BTreeMap<String, String>, name: &str| {
        map.keys().any(|k| k.eq_ignore_ascii_case(name))
    };
    match auth.auth_type {
        AuthType::Bearer => {
            if let Some(bearer) = &auth.bearer {
                if !bearer.token.is_empty() && !has_key(metadata, "authorization") {
                    metadata.insert(
                        "authorization".to_string(),
                        format!("Bearer {}", bearer.token),
                    );
                }
            }
        }
        AuthType::Basic => {
            if let Some(basic) = &auth.basic {
                if !has_key(metadata, "authorization") {
                    use base64::Engine;
                    let encoded = base64::engine::general_purpose::STANDARD
                        .encode(format!("{}:{}", basic.username, basic.password));
                    metadata.insert("authorization".to_string(), format!("Basic {encoded}"));
                }
            }
        }
        AuthType::ApiKey => {
            if let Some(api_key) = &auth.api_key {
                if api_key.add_to == ApiKeyTarget::Header
                    && !api_key.key.is_empty()
                    && !has_key(metadata, &api_key.key)
                {
                    metadata.insert(api_key.key.to_ascii_lowercase(), api_key.value.clone());
                }
            }
        }
        AuthType::None => {}
    }
}

pub async fn grpc_reflect(state: &CoreState, address: String) -> AppResult<Vec<GrpcService>> {
    let settings = crate::db::settings::get_settings(&state.data_dir)?;
    let vars = active_variable_map_for_collection(&state.data_dir, None)?;
    let resolved_address = interpolate(&address, &vars);
    let services = state
        .grpc_state
        .reflect_and_cache(&resolved_address, settings.verify_ssl_certificates)
        .await?;
    Ok(services)
}

pub async fn grpc_parse_proto(
    state: &CoreState,
    files: Vec<String>,
    include_dirs: Vec<String>,
) -> AppResult<Vec<GrpcService>> {
    let pool = state
        .grpc_state
        .get_or_compile_proto(&files, &include_dirs)
        .await?;
    Ok(descriptor_pool_to_services(&pool))
}

pub async fn grpc_invoke(state: &CoreState, request: GrpcRequest) -> AppResult<GrpcResponse> {
    let settings = crate::db::settings::get_settings(&state.data_dir)?;
    let validate_certificates = settings.verify_ssl_certificates;
    let start = Instant::now();

    let vars = active_variable_map_for_collection(
        &state.data_dir,
        Some(request.collection_id.as_str()),
    )?;
    let resolved_url = interpolate(&request.url, &vars);
    let resolved_message = interpolate(&request.message, &vars);
    let resolved_meta_rows = interpolate_kv_rows(&request.metadata, &vars);
    let resolved_auth = interpolate_auth(&request.auth, &vars);

    // Use cached descriptor pool (prevents recompiling/re-reflecting on every request)
    let pool = if request.use_reflection || request.proto_file_ids.is_empty() {
        state
            .grpc_state
            .get_or_reflect_pool(&resolved_url, validate_certificates, &request.service)
            .await?
    } else {
        state
            .grpc_state
            .get_or_compile_proto(&request.proto_file_ids, &[])
            .await?
    };

    let method_desc = find_method_descriptor(&pool, &request.service, &request.method)?;

    let mut metadata = BTreeMap::new();
    for row in resolved_meta_rows {
        if row.enabled && !row.key.trim().is_empty() {
            metadata.insert(row.key, row.value);
        }
    }
    apply_auth_metadata(&resolved_auth, &mut metadata);

    let is_streaming = method_desc.is_server_streaming() || method_desc.is_client_streaming();

    if is_streaming {
        let connection_id = Uuid::new_v4().to_string();
        let cancel_token = CancellationToken::new();

        let stream_handle = start_grpc_stream(
            cancel_token.clone(),
            &resolved_url,
            validate_certificates,
            method_desc.clone(),
            metadata,
            &resolved_message,
        )
        .await?;

        let active_stream = GrpcActiveStream {
            connection_id: connection_id.clone(),
            cancel_token,
            outbound_tx: stream_handle.outbound_tx,
            input_descriptor: method_desc.input(),
        };

        state.grpc_state.stream_manager.insert(active_stream).await;

        let event_bus = state.events.clone();
        let cid = connection_id.clone();
        let stream_manager = state.grpc_state.stream_manager.clone();
        let mut rx = stream_handle.rx;

        tokio::spawn(async move {
            while let Some(event) = rx.recv().await {
                let timestamp = chrono::Utc::now().to_rfc3339();
                match event {
                    StreamEvent::Message(data) => {
                        event_bus.send(
                            "grpc://message",
                            GrpcStreamEvent {
                                connection_id: cid.clone(),
                                direction: "received".to_string(),
                                message: data,
                                timestamp,
                            },
                        );
                    }
                    StreamEvent::Metadata(meta) => {
                        event_bus.send(
                            "grpc://metadata",
                            serde_json::json!({
                                "connectionId": cid,
                                "metadata": meta,
                            }),
                        );
                    }
                    StreamEvent::Error {
                        message,
                        code,
                        status_text,
                        metadata,
                    } => {
                        event_bus.send(
                            "grpc://message",
                            GrpcStreamEvent {
                                connection_id: cid.clone(),
                                direction: "received".to_string(),
                                message: format!("{}: {}", status_text, message),
                                timestamp: timestamp.clone(),
                            },
                        );
                        event_bus.send(
                            "grpc://status",
                            serde_json::json!({
                                "connectionId": cid,
                                "status": "error",
                                "error": message,
                                "statusCode": code,
                                "statusText": status_text,
                                "metadata": metadata,
                            }),
                        );
                    }
                    StreamEvent::Closed { metadata } => {
                        event_bus.send(
                            "grpc://status",
                            serde_json::json!({
                                "connectionId": cid,
                                "status": "closed",
                                "metadata": metadata,
                            }),
                        );
                    }
                }
            }
            let _ = stream_manager.remove(&cid).await;
        });

        let duration_ms = start.elapsed().as_millis() as u64;
        let mut resp_metadata = BTreeMap::new();
        resp_metadata.insert("x-veyak-connection-id".to_string(), connection_id);

        Ok(GrpcResponse {
            status: 0,
            status_text: "Streaming".to_string(),
            time_ms: duration_ms,
            size_bytes: 0,
            metadata: resp_metadata,
            message: "Stream established".to_string(),
        })
    } else {
        let unary_res = invoke_unary(
            &resolved_url,
            validate_certificates,
            method_desc,
            metadata,
            &resolved_message,
        )
        .await?;

        let duration_ms = start.elapsed().as_millis() as u64;

        Ok(GrpcResponse {
            status: unary_res.status,
            status_text: unary_res.status_text,
            time_ms: duration_ms,
            size_bytes: unary_res.message.len() as u64,
            metadata: unary_res.metadata,
            message: unary_res.message,
        })
    }
}

pub async fn grpc_send_message(
    state: &CoreState,
    connection_id: String,
    message: String,
) -> AppResult<()> {
    state
        .grpc_state
        .stream_manager
        .send_message(&connection_id, &message)
        .await
        .map_err(|e| veyak_error::AppError::GrpcError(e))?;

    let timestamp = chrono::Utc::now().to_rfc3339();
    state.events.send(
        events::GRPC_MESSAGE,
        GrpcStreamEvent {
            connection_id,
            direction: "sent".to_string(),
            message,
            timestamp,
        },
    );

    Ok(())
}

pub async fn grpc_cancel(state: &CoreState, connection_id: String) -> AppResult<()> {
    let cancelled = state.grpc_state.stream_manager.cancel(&connection_id).await;
    if cancelled {
        state.events.send(
            events::GRPC_STATUS,
            serde_json::json!({
                "connectionId": connection_id,
                "status": "cancelled",
            }),
        );
    }
    Ok(())
}
