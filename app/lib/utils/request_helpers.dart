import 'dart:math';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import '../bridge/models.dart';

enum RequestProtocol { rest, ws, grpc, graphql }

final _rng = Random();

/// Pure-Dart UUIDv4 generator (zero extra package dependency).
String newUuid() {
  final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  final h = bytes.map(hex).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

int _localCounter = 0;
String newLocalId([String prefix = 'row']) {
  _localCounter += 1;
  return '$prefix-$_localCounter-${DateTime.now().microsecondsSinceEpoch}';
}

AuthConfig emptyAuthConfig() => const AuthConfig(authType: AuthType.none);

RequestBody emptyRequestBody() => const RequestBody(
      mode: null,
      raw: '',
      formData: [],
      urlEncoded: [],
      files: [],
    );

RequestItem blankRestRequest({String collectionId = '', String? folderId}) {
  _localCounter += 1;
  return RequestItem.http(
    ApiRequest(
      id: 'new-$_localCounter',
      collectionId: collectionId,
      folderId: folderId,
      sortOrder: PlatformInt64Util.from(0),
      name: 'Untitled request',
      method: HttpMethod.get_,
      url: '',
      params: [KeyValueRow(id: newLocalId('p'), key: '', value: '', enabled: true)],
      headers: [KeyValueRow(id: newLocalId('h'), key: '', value: '', enabled: true)],
      cookies: const [],
      auth: emptyAuthConfig(),
      body: emptyRequestBody(),
    ),
  );
}

RequestItem blankWsRequest({String collectionId = '', String? folderId}) {
  _localCounter += 1;
  return RequestItem.http(
    ApiRequest(
      id: 'new-ws-$_localCounter',
      collectionId: collectionId,
      folderId: folderId,
      sortOrder: PlatformInt64Util.from(0),
      name: 'New WebSocket',
      method: HttpMethod.ws,
      url: 'wss://echo.websocket.org',
      params: const [],
      headers: [KeyValueRow(id: newLocalId('h'), key: '', value: '', enabled: true)],
      cookies: const [],
      auth: emptyAuthConfig(),
      body: emptyRequestBody(),
    ),
  );
}

RequestItem blankGrpcRequest({String collectionId = '', String? folderId}) {
  _localCounter += 1;
  return RequestItem.grpc(
    GrpcRequest(
      id: 'new-grpc-$_localCounter',
      collectionId: collectionId,
      folderId: folderId,
      name: 'New gRPC Request',
      sortOrder: PlatformInt64Util.from(0),
      url: '',
      service: '',
      method: '',
      methodType: GrpcMethodType.unary,
      metadata: [KeyValueRow(id: newLocalId('m'), key: '', value: '', enabled: true)],
      auth: emptyAuthConfig(),
      message: '{\n  \n}',
      useReflection: true,
      protoFileIds: const [],
    ),
  );
}

RequestItem blankGraphQlRequest({String collectionId = '', String? folderId}) {
  _localCounter += 1;
  return RequestItem.graphQl(
    GraphQlRequest(
      id: 'new-gql-$_localCounter',
      collectionId: collectionId,
      folderId: folderId,
      name: 'New GraphQL Request',
      method: 'QUERY',
      sortOrder: PlatformInt64Util.from(0),
      url: '',
      query: 'query {\n  \n}\n',
      variables: '{}',
      operationName: null,
      headers: [KeyValueRow(id: newLocalId('gh'), key: '', value: '', enabled: true)],
      auth: emptyAuthConfig(),
      requestType: GraphQlRequestType.query,
    ),
  );
}

RequestProtocol protocolOf(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) =>
        field0.method == HttpMethod.ws ? RequestProtocol.ws : RequestProtocol.rest,
      RequestItem_Grpc() => RequestProtocol.grpc,
      RequestItem_GraphQL() => RequestProtocol.graphql,
    };

String requestId(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => field0.id,
      RequestItem_Grpc(:final field0) => field0.id,
      RequestItem_GraphQL(:final field0) => field0.id,
    };

String requestCollectionId(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => field0.collectionId,
      RequestItem_Grpc(:final field0) => field0.collectionId,
      RequestItem_GraphQL(:final field0) => field0.collectionId,
    };

String? requestFolderId(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => field0.folderId,
      RequestItem_Grpc(:final field0) => field0.folderId,
      RequestItem_GraphQL(:final field0) => field0.folderId,
    };

String requestName(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => field0.name,
      RequestItem_Grpc(:final field0) => field0.name,
      RequestItem_GraphQL(:final field0) => field0.name,
    };

String requestUrl(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => field0.url,
      RequestItem_Grpc(:final field0) => field0.url,
      RequestItem_GraphQL(:final field0) => field0.url,
    };

String requestBadgeLabel(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => httpMethodLabel(field0.method),
      RequestItem_Grpc() => 'GRPC',
      RequestItem_GraphQL() => 'GQL',
    };

String httpMethodLabel(HttpMethod method) => switch (method) {
      HttpMethod.get_ => 'GET',
      HttpMethod.post => 'POST',
      HttpMethod.put => 'PUT',
      HttpMethod.patch => 'PATCH',
      HttpMethod.delete => 'DELETE',
      HttpMethod.options => 'OPTIONS',
      HttpMethod.head => 'HEAD',
      HttpMethod.ws => 'WS',
      HttpMethod.query => 'QUERY',
    };

HttpMethod httpMethodFromLabel(String label) => switch (label.toUpperCase()) {
      'GET' => HttpMethod.get_,
      'POST' => HttpMethod.post,
      'PUT' => HttpMethod.put,
      'PATCH' => HttpMethod.patch,
      'DELETE' => HttpMethod.delete,
      'OPTIONS' => HttpMethod.options,
      'HEAD' => HttpMethod.head,
      'WS' => HttpMethod.ws,
      'QUERY' => HttpMethod.query,
      _ => HttpMethod.get_,
    };

String scriptLanguageLabel(ScriptLanguage lang) => switch (lang) {
      ScriptLanguage.javascript => 'JavaScript',
      ScriptLanguage.python => 'Python',
      ScriptLanguage.go => 'Go',
      ScriptLanguage.rust => 'Rust',
    };

String bodyModeLabel(BodyMode? mode) => switch (mode) {
      null => 'None',
      BodyMode.json => 'JSON',
      BodyMode.formData => 'Form Data',
      BodyMode.urlencoded => 'URL Encoded',
      BodyMode.raw => 'Raw Text',
      BodyMode.multipart => 'Multipart',
    };

ApiRequest copyApiRequest(
  ApiRequest r, {
  String? id,
  String? collectionId,
  String? folderId,
  bool clearFolderId = false,
  PlatformInt64? sortOrder,
  String? name,
  HttpMethod? method,
  String? url,
  List<KeyValueRow>? params,
  List<KeyValueRow>? headers,
  List<CookieRow>? cookies,
  AuthConfig? auth,
  RequestBody? body,
  String? preRequestScript,
  bool clearPreScript = false,
  ScriptLanguage? preRequestLanguage,
  String? postRequestScript,
  bool clearPostScript = false,
  ScriptLanguage? postRequestLanguage,
}) {
  return ApiRequest(
    id: id ?? r.id,
    collectionId: collectionId ?? r.collectionId,
    folderId: clearFolderId ? null : (folderId ?? r.folderId),
    sortOrder: sortOrder ?? r.sortOrder,
    name: name ?? r.name,
    method: method ?? r.method,
    url: url ?? r.url,
    params: params ?? r.params,
    headers: headers ?? r.headers,
    cookies: cookies ?? r.cookies,
    auth: auth ?? r.auth,
    body: body ?? r.body,
    preRequestScript:
        clearPreScript ? null : (preRequestScript ?? r.preRequestScript),
    preRequestLanguage: preRequestLanguage ?? r.preRequestLanguage,
    postRequestScript:
        clearPostScript ? null : (postRequestScript ?? r.postRequestScript),
    postRequestLanguage: postRequestLanguage ?? r.postRequestLanguage,
  );
}

RequestBody copyRequestBody(
  RequestBody b, {
  BodyMode? mode,
  bool clearMode = false,
  String? raw,
  List<KeyValueRow>? formData,
  List<KeyValueRow>? urlEncoded,
  List<UploadedFile>? files,
}) {
  return RequestBody(
    mode: clearMode ? null : (mode ?? b.mode),
    raw: raw ?? b.raw,
    formData: formData ?? b.formData,
    urlEncoded: urlEncoded ?? b.urlEncoded,
    files: files ?? b.files,
  );
}

GraphQlRequest copyGraphQlRequest(
  GraphQlRequest r, {
  String? id,
  String? collectionId,
  String? folderId,
  bool clearFolderId = false,
  String? name,
  String? method,
  PlatformInt64? sortOrder,
  String? url,
  String? query,
  String? variables,
  String? operationName,
  bool clearOperationName = false,
  List<KeyValueRow>? headers,
  AuthConfig? auth,
  GraphQlRequestType? requestType,
}) {
  return GraphQlRequest(
    id: id ?? r.id,
    collectionId: collectionId ?? r.collectionId,
    folderId: clearFolderId ? null : (folderId ?? r.folderId),
    name: name ?? r.name,
    method: method ?? r.method,
    sortOrder: sortOrder ?? r.sortOrder,
    url: url ?? r.url,
    query: query ?? r.query,
    variables: variables ?? r.variables,
    operationName:
        clearOperationName ? null : (operationName ?? r.operationName),
    headers: headers ?? r.headers,
    auth: auth ?? r.auth,
    requestType: requestType ?? r.requestType,
  );
}

GrpcRequest copyGrpcRequest(
  GrpcRequest r, {
  String? id,
  String? collectionId,
  String? folderId,
  bool clearFolderId = false,
  String? name,
  PlatformInt64? sortOrder,
  String? url,
  String? service,
  String? method,
  GrpcMethodType? methodType,
  List<KeyValueRow>? metadata,
  AuthConfig? auth,
  String? message,
  bool? useReflection,
  List<String>? protoFileIds,
}) {
  return GrpcRequest(
    id: id ?? r.id,
    collectionId: collectionId ?? r.collectionId,
    folderId: clearFolderId ? null : (folderId ?? r.folderId),
    name: name ?? r.name,
    sortOrder: sortOrder ?? r.sortOrder,
    url: url ?? r.url,
    service: service ?? r.service,
    method: method ?? r.method,
    methodType: methodType ?? r.methodType,
    metadata: metadata ?? r.metadata,
    auth: auth ?? r.auth,
    message: message ?? r.message,
    useReflection: useReflection ?? r.useReflection,
    protoFileIds: protoFileIds ?? r.protoFileIds,
  );
}

RequestItem withRequestIdAndLocation(
  RequestItem item, {
  required String id,
  required String collectionId,
  String? folderId,
}) {
  return switch (item) {
    RequestItem_Http(:final field0) => RequestItem.http(
        copyApiRequest(field0,
            id: id,
            collectionId: collectionId,
            folderId: folderId,
            clearFolderId: folderId == null),
      ),
    RequestItem_Grpc(:final field0) => RequestItem.grpc(
        copyGrpcRequest(field0,
            id: id,
            collectionId: collectionId,
            folderId: folderId,
            clearFolderId: folderId == null),
      ),
    RequestItem_GraphQL(:final field0) => RequestItem.graphQl(
        copyGraphQlRequest(field0,
            id: id,
            collectionId: collectionId,
            folderId: folderId,
            clearFolderId: folderId == null),
      ),
  };
}

RequestItem withRequestName(RequestItem item, String name) => switch (item) {
      RequestItem_Http(:final field0) =>
        RequestItem.http(copyApiRequest(field0, name: name)),
      RequestItem_Grpc(:final field0) =>
        RequestItem.grpc(copyGrpcRequest(field0, name: name)),
      RequestItem_GraphQL(:final field0) =>
        RequestItem.graphQl(copyGraphQlRequest(field0, name: name)),
    };

RequestItem withRequestUrl(RequestItem item, String url) => switch (item) {
      RequestItem_Http(:final field0) =>
        RequestItem.http(copyApiRequest(field0, url: url)),
      RequestItem_Grpc(:final field0) =>
        RequestItem.grpc(copyGrpcRequest(field0, url: url)),
      RequestItem_GraphQL(:final field0) =>
        RequestItem.graphQl(copyGraphQlRequest(field0, url: url)),
  };

List<RequestItem> collectAllRequests(CollectionTree? tree) {
  if (tree == null) return const [];
  final out = <RequestItem>[...tree.requests];
  void walk(List<FolderNode> nodes) {
    for (final node in nodes) {
      out.addAll(node.requests);
      walk(node.children);
    }
  }
  walk(tree.folders);
  return out;
}

List<Folder> collectAllFolders(CollectionTree? tree) {
  if (tree == null) return const [];
  final out = <Folder>[];
  void walk(List<FolderNode> nodes) {
    for (final node in nodes) {
      out.add(node.folder);
      walk(node.children);
    }
  }
  walk(tree.folders);
  return out;
}
