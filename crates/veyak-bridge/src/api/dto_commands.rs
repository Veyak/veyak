//! Hand-maintained wrappers that return DTOs instead of the three
//! auto-opaqued model structs (`ApiResponse`, `GraphQlResponse`,
//! `GrpcResponse`). The generated `commands.rs` keeps its raw versions; the
//! Flutter app uses only these names.

use super::dto::{ApiResponseDto, GraphQlResponseDto, GrpcResponseDto};
use veyak_models::{ApiRequest, GraphQlRequest, GrpcRequest};

pub async fn send_request_dto(request: ApiRequest) -> Result<ApiResponseDto, String> {
    veyak_core::http::send_request(crate::core(), request)
        .await
        .map(ApiResponseDto::from)
        .map_err(|e| e.to_string())
}

pub async fn graphql_execute_dto(request: GraphQlRequest) -> Result<GraphQlResponseDto, String> {
    veyak_core::commands::graphql::graphql_execute(crate::core(), request)
        .await
        .map(GraphQlResponseDto::from)
        .map_err(|e| e.to_string())
}

pub async fn grpc_invoke_dto(request: GrpcRequest) -> Result<GrpcResponseDto, String> {
    veyak_core::commands::grpc::grpc_invoke(crate::core(), request)
        .await
        .map(GrpcResponseDto::from)
        .map_err(|e| e.to_string())
}
