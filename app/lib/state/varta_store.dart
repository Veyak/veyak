import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import '../bridge/api.dart' as api;
import '../bridge/models.dart';
import '../services/session_store.dart';
import '../utils/formatters.dart';
import '../utils/request_helpers.dart';
import 'workspace_store.dart';

enum WsStatus { disconnected, connecting, connected }

enum WsProtocol { raw, graphqlWs }

enum GrpcCallStatus { idle, invoking, streaming, ok, error, cancelled }

enum GraphQlCallStatus { idle, sending, streaming, ok, error, cancelled }

enum ExportTargetKind { collection, workspace, environment }

class ExportModalTarget {
  final ExportTargetKind kind;
  final String? id;
  const ExportModalTarget({required this.kind, this.id});
}

class StreamMessageItem {
  final String id;
  final String? connectionId;
  final String direction; // sent | received | closed | data | error | complete | connecting
  final String data;
  final String timestamp;
  final bool isError;
  final String? statusCode;
  final int? latencyMs;

  const StreamMessageItem({
    required this.id,
    this.connectionId,
    required this.direction,
    required this.data,
    required this.timestamp,
    this.isError = false,
    this.statusCode,
    this.latencyMs,
  });
}

class RequestTabState {
  final String id;
  RequestItem request;
  bool isDirty;
  bool isSending;
  ApiResponseDto? response;
  HistoryEntry? activeHistoryEntry;
  String? error;

  // WebSocket state
  WsStatus wsStatus;
  String? wsConnectionId;
  List<StreamMessageItem> wsMessages;
  List<WsSavedMessage> wsSavedMessages;
  WsProtocol wsProtocol;
  List<String> wsGqlSubscriptionIds;

  // GraphQL state
  GraphQlCallStatus graphqlCallStatus;
  GraphQlResponseDto? graphqlResponse;
  GraphQlSchema? graphqlSchema;
  bool graphqlSchemaLoading;
  List<StreamMessageItem> graphqlSubscriptionMessages;
  String? graphqlConnectionId;

  // gRPC state
  bool grpcTlsEnabled;
  GrpcCallStatus grpcCallStatus;
  List<GrpcService> grpcServices;
  GrpcService? grpcSelectedService;
  GrpcMethod? grpcSelectedMethod;
  bool grpcReflectionLoading;
  String? grpcConnectionId;
  List<StreamMessageItem> grpcMessages;
  Map<String, String> grpcResponseMetadata;
  ({int code, String text})? grpcResponseStatus;
  int? grpcLastLatencyMs;

  RequestTabState({
    required this.id,
    required this.request,
    this.isDirty = false,
    this.isSending = false,
    this.response,
    this.activeHistoryEntry,
    this.error,
    this.wsStatus = WsStatus.disconnected,
    this.wsConnectionId,
    List<StreamMessageItem>? wsMessages,
    List<WsSavedMessage>? wsSavedMessages,
    this.wsProtocol = WsProtocol.raw,
    List<String>? wsGqlSubscriptionIds,
    this.graphqlCallStatus = GraphQlCallStatus.idle,
    this.graphqlResponse,
    this.graphqlSchema,
    this.graphqlSchemaLoading = false,
    List<StreamMessageItem>? graphqlSubscriptionMessages,
    this.graphqlConnectionId,
    this.grpcTlsEnabled = false,
    this.grpcCallStatus = GrpcCallStatus.idle,
    List<GrpcService>? grpcServices,
    this.grpcSelectedService,
    this.grpcSelectedMethod,
    this.grpcReflectionLoading = false,
    this.grpcConnectionId,
    List<StreamMessageItem>? grpcMessages,
    Map<String, String>? grpcResponseMetadata,
    this.grpcResponseStatus,
    this.grpcLastLatencyMs,
  })  : wsMessages = wsMessages ?? [],
        wsSavedMessages = wsSavedMessages ?? [],
        wsGqlSubscriptionIds = wsGqlSubscriptionIds ?? [],
        graphqlSubscriptionMessages = graphqlSubscriptionMessages ?? [],
        grpcServices = grpcServices ?? [],
        grpcMessages = grpcMessages ?? [],
        grpcResponseMetadata = grpcResponseMetadata ?? {};
}

class VartaStore extends ChangeNotifier {
  /// Store-level error, shown as a toast in the main shell.
  String? error;

  /// Clear the displayed error (toast dismiss).
  void clearError() {
    error = null;
    _notify();
  }

  final WorkspaceStore workspaceStore;

  List<RequestTabState> tabs = [];
  String? activeTabId;

  List<HistoryEntry> historyEntries = const [];
  Map<String, List<HistoryEntry>> requestHistoryCache = {};

  bool isCommandPaletteOpen = false;
  bool isHistoryOpen = false;
  bool isEnvEditorOpen = false;
  bool isThemePickerOpen = false;
  bool isImportModalOpen = false;
  String? importTargetCollectionId;
  bool isExportModalOpen = false;
  ExportModalTarget? exportModalTarget;
  bool isCodeSnippetOpen = false;
  bool isNewReqSaveOpen = false;

  StreamSubscription<CoreEventDto>? _eventSub;
  bool _disposed = false;
  final Map<String, List<CoreEventDto>> _pendingEvents = {};
  final Set<String> _cancelledGrpcCids = {};
  final Set<String> _cancelledGraphqlCids = {};
  final SessionStore _sessionStore = SessionStore();

  VartaStore({required this.workspaceStore});

  // -------------------------------------------------------------------------
  // UI session persistence (reopen the app exactly as it was closed)
  // -------------------------------------------------------------------------

  bool _isPersistableTabId(String id) =>
      !id.startsWith('new-') && !id.startsWith('hist-');

  void _persistSession() {
    final ids = [
      for (final t in tabs)
        if (_isPersistableTabId(t.id)) t.id,
    ];
    final active =
        activeTabId != null && _isPersistableTabId(activeTabId!)
            ? activeTabId
            : null;
    unawaited(_sessionStore.write(ids, active));
  }

  /// Reopens the tabs that were open when the app was last closed.
  Future<void> restoreSession() async {
    final session = await _sessionStore.read();
    if (session == null || session.openTabs.isEmpty) return;
    for (final id in session.openTabs) {
      if (_disposed) return;
      try {
        final request = await api.getRequest(requestid: id);
        openRequest(request);
      } catch (_) {
        // Request was deleted or is unreadable — skip it.
      }
    }
    final active = session.activeTab;
    if (active != null && tabs.any((t) => t.id == active)) {
      activeTabId = active;
      _notify();
    }
  }

  void _bufferEarlyEvent(String cid, CoreEventDto ev) {
    if (cid.isEmpty) return;
    final list = _pendingEvents.putIfAbsent(cid, () => []);
    list.add(ev);
    if (list.length > 64) {
      list.removeAt(0);
    }
    if (_pendingEvents.length > 32) {
      _pendingEvents.remove(_pendingEvents.keys.first);
    }
  }

  void _drainPendingEvents(String cid) {
    final queued = _pendingEvents.remove(cid);
    if (queued == null || queued.isEmpty) return;
    for (final ev in queued) {
      _handleCoreEvent(ev, fromReplay: true);
    }
  }

  RequestTabState? get activeTab {
    if (activeTabId == null) return null;
    for (final t in tabs) {
      if (t.id == activeTabId) return t;
    }
    return null;
  }

  void startEventListener() {
    if (_eventSub != null) return;
    _eventSub = api.subscribeEvents().listen(
          _handleCoreEvent,
          onError: (Object err) {
            debugPrint('Core event stream error: $err');
          },
        );
  }

  @override
  void dispose() {
    _disposed = true;
    _eventSub?.cancel();
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _handleCoreEvent(CoreEventDto ev, {bool fromReplay = false}) {
    dynamic decoded;
    try {
      decoded = jsonDecode(ev.payloadJson);
    } catch (_) {
      decoded = null;
    }
    final map = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};

    switch (ev.name) {
      case 'ws://message':
        final cid = map['connectionId'] as String? ?? '';
        final direction = map['direction'] as String? ?? 'received';
        final data = map['data'] as String? ?? '';
        final ts = map['timestamp'] as String? ?? DateTime.now().toIso8601String();
        var matched = false;
        for (final tab in tabs) {
          if (tab.wsConnectionId == cid) {
            matched = true;
            tab.wsMessages = [
              ...tab.wsMessages,
              StreamMessageItem(
                id: newUuid(),
                connectionId: cid,
                direction: direction,
                data: data,
                timestamp: ts,
              ),
            ];
            if (direction == 'closed') {
              tab.wsStatus = WsStatus.disconnected;
              tab.wsConnectionId = null;
            }
          }
        }
        if (!matched && !fromReplay) {
          _bufferEarlyEvent(cid, ev);
        } else if (matched) {
          _notify();
        }
        break;

      case 'ws://status':
        final cid = map['connectionId'] as String? ?? '';
        final status = map['status'] as String? ?? '';
        if (status == 'disconnected') {
          var matched = false;
          for (final tab in tabs) {
            if (tab.wsConnectionId == cid) {
              matched = true;
              tab.wsStatus = WsStatus.disconnected;
              tab.wsConnectionId = null;
            }
          }
          if (!matched && !fromReplay) {
            _bufferEarlyEvent(cid, ev);
          } else if (matched) {
            _notify();
          }
        }
        break;

      case 'grpc://message':
        final cid = map['connectionId'] as String? ?? '';
        final dir = map['direction'] as String? ?? 'received';
        final msg = map['message'] as String? ?? '';
        final ts = map['timestamp'] as String? ?? DateTime.now().toIso8601String();
        final isErr = dir == 'received' &&
            (msg.startsWith('Error:') ||
                msg.contains('gRPC Error') ||
                RegExp(r'^[A-Z][A-Z0-9_]+:\s').hasMatch(msg));
        var matched = false;
        for (final tab in tabs) {
          if (tab.grpcConnectionId == cid) {
            matched = true;
            tab.grpcMessages = [
              ...tab.grpcMessages,
              StreamMessageItem(
                id: newUuid(),
                connectionId: cid,
                direction: dir,
                data: msg,
                timestamp: ts,
                isError: isErr,
                statusCode: isErr ? 'ERROR' : null,
              ),
            ];
          }
        }
        if (!matched && !fromReplay && !_cancelledGrpcCids.contains(cid)) {
          _bufferEarlyEvent(cid, ev);
        } else if (matched) {
          _notify();
        }
        break;

      case 'grpc://metadata':
        final cid = map['connectionId'] as String? ?? '';
        final rawMeta = map['metadata'];
        if (rawMeta is Map) {
          final meta = rawMeta.map(
              (k, v) => MapEntry(k.toString(), v?.toString() ?? ''));
          var matched = false;
          for (final tab in tabs) {
            if (tab.grpcConnectionId == cid) {
              matched = true;
              tab.grpcResponseMetadata = {...tab.grpcResponseMetadata, ...meta};
            }
          }
          if (!matched && !fromReplay && !_cancelledGrpcCids.contains(cid)) {
            _bufferEarlyEvent(cid, ev);
          } else if (matched) {
            _notify();
          }
        }
        break;

      case 'grpc://status':
        final cid = map['connectionId'] as String? ?? '';
        final status = map['status'] as String? ?? '';
        final statusCode = (map['statusCode'] as num?)?.toInt();
        final statusText = map['statusText'] as String?;
        final errText = map['error'] as String?;
        final rawMeta = map['metadata'];
        if (_cancelledGrpcCids.contains(cid) && status == 'closed') {
          _cancelledGrpcCids.remove(cid);
          break;
        }
        var matched = false;
        for (final tab in tabs) {
          if (tab.grpcConnectionId == cid) {
            matched = true;
            if (rawMeta is Map) {
              tab.grpcResponseMetadata = {
                ...tab.grpcResponseMetadata,
                ...rawMeta.map(
                    (k, v) => MapEntry(k.toString(), v?.toString() ?? '')),
              };
            }
            if (status == 'closed') {
              tab.grpcCallStatus = GrpcCallStatus.ok;
              tab.grpcResponseStatus = (
                code: statusCode ?? 0,
                text: statusText ?? 'OK',
              );
              tab.grpcConnectionId = null;
            } else if (status == 'cancelled') {
              tab.grpcCallStatus = GrpcCallStatus.cancelled;
              tab.grpcResponseStatus = (code: 1, text: 'CANCELLED');
              tab.grpcConnectionId = null;
              _cancelledGrpcCids.remove(cid);
            } else if (status == 'error') {
              tab.grpcCallStatus = GrpcCallStatus.error;
              if (errText != null && errText.isNotEmpty) {
                tab.error = errText;
              }
              tab.grpcResponseStatus = (
                code: statusCode ?? 2,
                text: statusText ?? 'ERROR',
              );
              tab.grpcConnectionId = null;
            }
          }
        }
        if (!matched && !fromReplay && !_cancelledGrpcCids.contains(cid)) {
          _bufferEarlyEvent(cid, ev);
        } else if (matched) {
          _notify();
        }
        break;

      case 'graphql://event':
        final cid = map['connectionId'] as String? ?? '';
        final eventType = map['eventType'] as String? ?? 'data';
        final payload = map['payload'] as String? ?? '';
        final ts = map['timestamp'] as String? ?? DateTime.now().toIso8601String();
        if (_cancelledGraphqlCids.contains(cid) && eventType == 'complete') {
          _cancelledGraphqlCids.remove(cid);
          break;
        }
        for (final tab in tabs) {
          final isTabStream = tab.graphqlConnectionId == cid ||
              (tab.graphqlCallStatus == GraphQlCallStatus.streaming &&
                  tab.graphqlConnectionId != null &&
                  requestId(tab.request) == cid);
          if (isTabStream) {
            if (eventType != 'ping' && eventType != 'connecting') {
              tab.graphqlSubscriptionMessages = [
                ...tab.graphqlSubscriptionMessages,
                StreamMessageItem(
                  id: newUuid(),
                  connectionId: cid,
                  direction: eventType,
                  data: payload,
                  timestamp: ts,
                  isError: eventType == 'error',
                ),
              ];
            }
            if (eventType == 'complete') {
              tab.graphqlCallStatus = GraphQlCallStatus.ok;
              tab.graphqlConnectionId = null;
            } else if (eventType == 'error') {
              tab.graphqlCallStatus = GraphQlCallStatus.error;
              tab.graphqlConnectionId = null;
            } else {
              tab.graphqlCallStatus = GraphQlCallStatus.streaming;
            }
          }
        }
        _notify();
        break;

      case 'deep-link://theme-install':
        final id = map['id'] as String?;
        if (id != null && id.isNotEmpty) {
          workspaceStore.openInstallThemeModal(id);
        }
        break;
    }
  }

  // -------------------------------------------------------------------------
  // Modal / Drawer toggles
  // -------------------------------------------------------------------------

  void toggleCommandPalette([bool? open]) {
    isCommandPaletteOpen = open ?? !isCommandPaletteOpen;
    _notify();
  }

  void toggleHistory([bool? open]) {
    isHistoryOpen = open ?? !isHistoryOpen;
    if (isHistoryOpen) fetchHistory();
    _notify();
  }

  void openEnvEditor() {
    isEnvEditorOpen = true;
    _notify();
  }

  void closeEnvEditor() {
    isEnvEditorOpen = false;
    _notify();
  }

  void openThemePicker() {
    if (workspaceStore.themes.isEmpty) {
      workspaceStore.fetchThemes();
    }
    workspaceStore.previousActiveTheme = workspaceStore.activeTheme;
    isThemePickerOpen = true;
    _notify();
  }

  void closeThemePicker() {
    isThemePickerOpen = false;
    _notify();
  }

  void openImportModal([String? targetCollectionId]) {
    importTargetCollectionId = targetCollectionId;
    isImportModalOpen = true;
    _notify();
  }

  void closeImportModal() {
    isImportModalOpen = false;
    importTargetCollectionId = null;
    _notify();
  }

  void openExportModal([ExportModalTarget? target]) {
    exportModalTarget = target;
    isExportModalOpen = true;
    _notify();
  }

  void closeExportModal() {
    isExportModalOpen = false;
    exportModalTarget = null;
    _notify();
  }

  void openCodeSnippetModal() {
    isCodeSnippetOpen = true;
    _notify();
  }

  void closeCodeSnippetModal() {
    isCodeSnippetOpen = false;
    _notify();
  }

  void closeNewReqSaveModal() {
    isNewReqSaveOpen = false;
    _notify();
  }

  // -------------------------------------------------------------------------
  // Tabs & Request editing
  // -------------------------------------------------------------------------

  void openRequest(RequestItem request) {
    final reqId = requestId(request);
    for (final t in tabs) {
      if (requestId(t.request) == reqId) {
        activeTabId = t.id;
        _notify();
        _persistSession();
        return;
      }
    }
    final tab = RequestTabState(id: reqId, request: request);
    tabs = [...tabs, tab];
    activeTabId = tab.id;
    _notify();

    if (protocolOf(request) == RequestProtocol.ws) {
      loadSavedMessages(reqId);
    } else if (request is RequestItem_Grpc &&
        !request.field0.useReflection &&
        request.field0.protoFileIds.isNotEmpty) {
      api
          .grpcParseProto(
              files: request.field0.protoFileIds, includeDirs: const [])
          .then((services) {
        if (!_disposed) {
          tab.grpcServices = services;
          _notify();
        }
      }).catchError((_) {});
    }
    if (!reqId.startsWith('new-') && !reqId.startsWith('hist-')) {
      fetchRequestHistory(reqId);
    }
    _persistSession();
  }

  void closeTabsForRequestIds(Iterable<String> requestIds) {
    final ids = requestIds.toSet();
    if (ids.isEmpty) return;
    final toClose = tabs
        .where((t) => ids.contains(requestId(t.request)))
        .map((t) => t.id)
        .toList();
    for (final id in toClose) {
      closeTab(id);
    }
  }

  void closeTabsForCollection(String collectionId) {
    if (collectionId.isEmpty) return;
    final toClose = tabs
        .where((t) => requestCollectionId(t.request) == collectionId)
        .map((t) => t.id)
        .toList();
    for (final id in toClose) {
      closeTab(id);
    }
  }

  void newTab([RequestProtocol protocol = RequestProtocol.rest]) {
    final RequestItem req = switch (protocol) {
      RequestProtocol.rest => blankRestRequest(),
      RequestProtocol.ws => blankWsRequest(),
      RequestProtocol.grpc => blankGrpcRequest(),
      RequestProtocol.graphql => blankGraphQlRequest(),
    };
    final tab = RequestTabState(id: requestId(req), request: req);
    tabs = [...tabs, tab];
    activeTabId = tab.id;
    _notify();
    _persistSession();
  }

  void closeTab(String tabId) {
    final idx = tabs.indexWhere((t) => t.id == tabId);
    if (idx == -1) return;
    final tab = tabs[idx];
    if (tab.wsConnectionId != null) {
      api.wsDisconnect(connectionId: tab.wsConnectionId!).catchError((_) {});
    }
    if (tab.graphqlConnectionId != null) {
      api.graphqlUnsubscribe(connectionId: tab.graphqlConnectionId!).catchError((_) {});
    }
    if (tab.grpcConnectionId != null) {
      api.grpcCancel(connectionId: tab.grpcConnectionId!).catchError((_) {});
    }

    tabs = tabs.where((t) => t.id != tabId).toList();
    if (activeTabId == tabId) {
      activeTabId = tabs.isNotEmpty
          ? tabs[idx >= tabs.length ? tabs.length - 1 : idx].id
          : null;
    }
    _notify();
    _persistSession();
  }

  void setActiveTab(String tabId) {
    if (activeTabId == tabId) return;
    activeTabId = tabId;
    _notify();
    _persistSession();
  }

  void updateActiveRequest(RequestItem Function(RequestItem current) updater,
      {bool markDirty = true}) {
    final tab = activeTab;
    if (tab == null) return;
    tab.request = updater(tab.request);
    if (markDirty) tab.isDirty = true;
    _notify();
  }

  void syncSavedRequestInTabs(RequestItem updated) {
    final id = requestId(updated);
    var changed = false;
    for (final tab in tabs) {
      if (requestId(tab.request) == id) {
        tab.request = updated;
        changed = true;
      }
    }
    if (changed) _notify();
  }

  Future<void> saveActiveRequest() async {
    final tab = activeTab;
    if (tab == null) return;
    final colId = requestCollectionId(tab.request);
    final reqId = requestId(tab.request);
    if ((reqId.startsWith('new-') || reqId.startsWith('hist-')) &&
        colId.isEmpty) {
      isNewReqSaveOpen = true;
      _notify();
      return;
    }

    var toSave = tab.request;
    if (reqId.startsWith('new-') || reqId.startsWith('hist-')) {
      final newId = newUuid();
      toSave = withRequestIdAndLocation(
        toSave,
        id: newId,
        collectionId: colId,
        folderId: requestFolderId(toSave),
      );
      tab.request = toSave;
    }

    try {
      await api.saveRequest(request: toSave);
      tab.isDirty = false;
      _notify();
      if (colId.isNotEmpty) {
        await workspaceStore.fetchCollectionTree(colId);
      } else {
        await workspaceStore.fetchCollections();
      }
    } catch (e) {
      tab.error = 'Failed to save request: $e';
      _notify();
    }
  }

  Future<void> saveNewRequestTo({
    required String collectionId,
    String? folderId,
    required String name,
  }) async {
    final tab = activeTab;
    if (tab == null) return;
    final newId = newUuid();
    final renamed = withRequestName(
        tab.request, name.trim().isEmpty ? 'Untitled' : name.trim());
    final saved = withRequestIdAndLocation(
      renamed,
      id: newId,
      collectionId: collectionId,
      folderId: folderId,
    );
    try {
      await api.saveRequest(request: saved);
      tab.request = saved;
      tab.isDirty = false;
      isNewReqSaveOpen = false;
      _notify();
      await workspaceStore.fetchCollectionTree(collectionId);
    } catch (e) {
      tab.error = 'Failed to save request: $e';
      _notify();
    }
  }

  // -------------------------------------------------------------------------
  // HTTP / REST execution
  // -------------------------------------------------------------------------

  Future<void> sendActiveRequest() async {
    final tab = activeTab;
    if (tab == null) return;
    final req = tab.request;
    if (req is! RequestItem_Http) return;

    tab.isSending = true;
    tab.error = null;
    tab.activeHistoryEntry = null;
    _notify();

    try {
      final res = await api.sendRequestDto(request: req.field0);
      tab.response = res;
      tab.isSending = false;
      _notify();
      if ((res.envUpdates != null && res.envUpdates!.isNotEmpty) ||
          (req.field0.collectionId.isNotEmpty &&
              workspaceStore.environments.isEmpty)) {
        await workspaceStore.fetchEnvironments(
          req.field0.collectionId.isEmpty
              ? workspaceStore.activeCollectionId
              : req.field0.collectionId,
        );
      }
      await fetchHistory();
      final rid = req.field0.id;
      if (!rid.startsWith('new-')) {
        await fetchRequestHistory(rid);
      }
    } catch (e) {
      tab.isSending = false;
      tab.response = null;
      tab.error = e.toString();
      _notify();
    }
  }

  // -------------------------------------------------------------------------
  // WebSocket
  // -------------------------------------------------------------------------

  void setWsProtocol(WsProtocol proto) {
    final tab = activeTab;
    if (tab == null) return;
    tab.wsProtocol = proto;
    _notify();
  }

  void clearWsMessages() {
    final tab = activeTab;
    if (tab == null) return;
    tab.wsMessages = [];
    _notify();
  }

  Future<void> connectWebSocket() async {
    final tab = activeTab;
    if (tab == null) return;
    final req = tab.request;
    if (req is! RequestItem_Http) return;

    tab.wsStatus = WsStatus.connecting;
    tab.wsMessages = [];
    tab.wsGqlSubscriptionIds = [];
    tab.error = null;
    _notify();

    try {
      final envVars = workspaceStore.activeEnvMap;
      var targetUrl = interpolateVariables(req.field0.url, envVars);
      if (req.field0.params.isNotEmpty) {
        targetUrl = syncParamsIntoUrl(targetUrl, [
          for (final p in req.field0.params)
            KeyValueRow(
              id: p.id,
              key: interpolateVariables(p.key, envVars),
              value: interpolateVariables(p.value, envVars),
              enabled: p.enabled,
            ),
        ]);
      }

      final headers = <(String, String)>[
        for (final h in req.field0.headers)
          if (h.enabled && h.key.isNotEmpty)
            (
              interpolateVariables(h.key, envVars),
              interpolateVariables(h.value, envVars),
            ),
      ];
      switch (req.field0.auth.authType) {
        case AuthType.bearer:
          final tok = interpolateVariables(
              req.field0.auth.bearer?.token ?? '', envVars);
          if (tok.isNotEmpty) headers.add(('Authorization', 'Bearer $tok'));
        case AuthType.basic:
          final u = interpolateVariables(
              req.field0.auth.basic?.username ?? '', envVars);
          final p = interpolateVariables(
              req.field0.auth.basic?.password ?? '', envVars);
          headers.add(('Authorization', 'Basic ${base64Encode(utf8.encode('$u:$p'))}'));
        case AuthType.apiKey:
          final ak = req.field0.auth.apiKey;
          if (ak != null && ak.key.isNotEmpty) {
            final akVal = interpolateVariables(ak.value, envVars);
            if (ak.addTo == ApiKeyTarget.header) {
              headers.add((interpolateVariables(ak.key, envVars), akVal));
            } else {
              final sep = targetUrl.contains('?') ? '&' : '?';
              targetUrl =
                  '$targetUrl$sep${Uri.encodeQueryComponent(interpolateVariables(ak.key, envVars))}=${Uri.encodeQueryComponent(akVal)}';
            }
          }
        case AuthType.none:
          break;
      }
      if (tab.wsProtocol == WsProtocol.graphqlWs) {
        final hasProto = headers
            .any((e) => e.$1.toLowerCase() == 'sec-websocket-protocol');
        if (!hasProto) {
          headers.add(('Sec-WebSocket-Protocol', 'graphql-transport-ws'));
        }
      }

      final cid = await api.wsConnect(url: targetUrl, headers: headers);
      tab.wsConnectionId = cid;
      tab.wsStatus = WsStatus.connected;
      _notify();
      _drainPendingEvents(cid);

      if (tab.wsProtocol == WsProtocol.graphqlWs) {
        await api.wsSend(
          connectionId: cid,
          message: jsonEncode({'type': 'connection_init'}),
        );
      }
    } catch (e) {
      tab.wsStatus = WsStatus.disconnected;
      tab.wsConnectionId = null;
      tab.error = e.toString();
      tab.wsMessages = [
        ...tab.wsMessages,
        StreamMessageItem(
          id: newUuid(),
          direction: 'received',
          data: 'Connection failed: $e',
          timestamp: DateTime.now().toIso8601String(),
          isError: true,
        ),
      ];
      _notify();
    }
  }

  Future<void> disconnectWebSocket() async {
    final tab = activeTab;
    if (tab == null || tab.wsConnectionId == null) return;
    final cid = tab.wsConnectionId!;
    if (tab.wsProtocol == WsProtocol.graphqlWs &&
        tab.wsGqlSubscriptionIds.isNotEmpty) {
      for (final subId in tab.wsGqlSubscriptionIds) {
        try {
          await api.wsSend(
            connectionId: cid,
            message: jsonEncode({'id': subId, 'type': 'complete'}),
          );
        } catch (_) {}
      }
      tab.wsGqlSubscriptionIds = [];
    }
    try {
      await api.wsDisconnect(connectionId: cid);
    } catch (e) {
      tab.error = e.toString();
    }
    tab.wsConnectionId = null;
    tab.wsStatus = WsStatus.disconnected;
    _notify();
  }

  Future<void> sendWsMessage(String message) async {
    final tab = activeTab;
    if (tab == null || tab.wsConnectionId == null) {
      tab?.wsMessages = [
        ...tab.wsMessages,
        StreamMessageItem(
          id: newUuid(),
          direction: 'received',
          data: 'Cannot send: WebSocket is not connected',
          timestamp: DateTime.now().toIso8601String(),
          isError: true,
        ),
      ];
      _notify();
      return;
    }

    var payload = interpolateVariables(message, workspaceStore.activeEnvMap);
    if (tab.wsProtocol == WsProtocol.graphqlWs) {
      final subId = newUuid();
      tab.wsGqlSubscriptionIds = [...tab.wsGqlSubscriptionIds, subId];
      try {
        final decoded = jsonDecode(payload);
        payload = jsonEncode({
          'id': subId,
          'type': 'subscribe',
          'payload': decoded,
        });
      } catch (_) {}
    }

    try {
      await api.wsSend(connectionId: tab.wsConnectionId!, message: payload);
    } catch (e) {
      tab.error = e.toString();
      _notify();
    }
  }

  Future<void> loadSavedMessages(String reqId) async {
    if (reqId.startsWith('new-')) return;
    try {
      final list = await api.wsListSavedMessages(requestId: reqId);
      for (final tab in tabs) {
        if (requestId(tab.request) == reqId) {
          tab.wsSavedMessages = list;
        }
      }
      _notify();
    } catch (_) {}
  }

  Future<void> addSavedMessage(String reqId, String name, String data) async {
    try {
      final msg = await api.wsAddSavedMessage(
          requestId: reqId, name: name, data: data);
      for (final tab in tabs) {
        if (requestId(tab.request) == reqId) {
          tab.wsSavedMessages = [...tab.wsSavedMessages, msg];
        }
      }
      _notify();
    } catch (_) {}
  }

  Future<void> updateSavedMessage(String reqId, WsSavedMessage msg) async {
    try {
      await api.wsUpdateSavedMessage(requestId: reqId, message: msg);
      for (final tab in tabs) {
        if (requestId(tab.request) == reqId) {
          tab.wsSavedMessages = tab.wsSavedMessages
              .map((m) => m.id == msg.id ? msg : m)
              .toList();
        }
      }
      _notify();
    } catch (_) {}
  }

  Future<void> deleteSavedMessage(String reqId, String messageId) async {
    try {
      await api.wsDeleteSavedMessage(
          requestId: reqId, messageId: messageId);
      for (final tab in tabs) {
        if (requestId(tab.request) == reqId) {
          tab.wsSavedMessages = tab.wsSavedMessages
              .where((m) => m.id != messageId)
              .toList();
        }
      }
      _notify();
    } catch (_) {}
  }

  // -------------------------------------------------------------------------
  // GraphQL
  // -------------------------------------------------------------------------

  Future<void> loadGraphqlSchema() async {
    final tab = activeTab;
    if (tab == null) return;
    final req = tab.request;
    if (req is! RequestItem_GraphQL) return;
    if (req.field0.url.trim().isEmpty) {
      error = 'Enter a GraphQL endpoint URL before loading the schema.';
      _notify();
      return;
    }

    tab.graphqlSchemaLoading = true;
    tab.error = null;
    _notify();

    try {
      final envVars = workspaceStore.activeEnvMap;
      tab.graphqlSchema = await api.graphqlIntrospect(
        url: interpolateVariables(req.field0.url, envVars),
        headers: [
          for (final h in req.field0.headers)
            if (h.enabled && h.key.trim().isNotEmpty)
              KeyValueRow(
                id: h.id,
                key: interpolateVariables(h.key, envVars),
                value: interpolateVariables(h.value, envVars),
                enabled: h.enabled,
              ),
        ],
        auth: req.field0.auth,
      );
    } catch (e) {
      tab.error = e.toString();
    } finally {
      tab.graphqlSchemaLoading = false;
      _notify();
    }
  }

  GraphQlRequest _withResolvedOpName(GraphQlRequest r) {
    if (r.operationName != null && r.operationName!.isNotEmpty) return r;
    final m = RegExp(r'(?:^|\s)(?:query|mutation|subscription)\s+([A-Za-z0-9_]+)')
        .firstMatch(r.query);
    if (m != null && m.group(1) != null) {
      return copyGraphQlRequest(r, operationName: m.group(1)!);
    }
    return r;
  }

  Future<void> invokeGraphql() async {
    final tab = activeTab;
    if (tab == null) return;
    final item = tab.request;
    if (item is! RequestItem_GraphQL) return;

    final req = _withResolvedOpName(item.field0);
    tab.graphqlCallStatus = GraphQlCallStatus.sending;
    tab.graphqlResponse = null;
    tab.error = null;
    _notify();

    try {
      final res = await api.graphqlExecuteDto(request: req);
      tab.graphqlResponse = res;
      tab.graphqlCallStatus =
          res.errors != null && res.errors!.isNotEmpty
              ? GraphQlCallStatus.error
              : GraphQlCallStatus.ok;
      _notify();
      await fetchHistory();
    } catch (e) {
      tab.graphqlCallStatus = GraphQlCallStatus.error;
      tab.graphqlResponse = GraphQlResponseDto(
        status: 0,
        statusText: 'Request Failed',
        timeMs: BigInt.zero,
        sizeBytes: BigInt.zero,
        headers: const [],
        errors: const JsonEncoder.withIndent('  ')
            .convert([{'message': e.toString()}]),
      );
      tab.error = e.toString();
      _notify();
    }
  }

  Future<void> subscribeGraphql() async {
    final tab = activeTab;
    if (tab == null) return;
    final item = tab.request;
    if (item is! RequestItem_GraphQL) return;

    final req = _withResolvedOpName(item.field0);
    tab.graphqlCallStatus = GraphQlCallStatus.streaming;
    tab.graphqlSubscriptionMessages = [];
    tab.graphqlConnectionId = req.id;
    tab.error = null;
    _notify();

    try {
      final cid = await api.graphqlSubscribe(request: req);
      if (cid.isNotEmpty) tab.graphqlConnectionId = cid;
      _notify();
    } catch (e) {
      tab.graphqlCallStatus = GraphQlCallStatus.error;
      tab.graphqlConnectionId = null;
      tab.error = e.toString();
      tab.graphqlSubscriptionMessages = [
        ...tab.graphqlSubscriptionMessages,
        StreamMessageItem(
          id: newUuid(),
          direction: 'error',
          data: e.toString(),
          timestamp: DateTime.now().toIso8601String(),
          isError: true,
        ),
      ];
      _notify();
    }
  }

  Future<void> cancelGraphqlSubscription() async {
    final tab = activeTab;
    if (tab == null) return;
    final cid = tab.graphqlConnectionId ?? requestId(tab.request);
    _cancelledGraphqlCids.add(cid);
    try {
      await api.graphqlUnsubscribe(connectionId: cid);
    } catch (_) {}
    tab.graphqlCallStatus = GraphQlCallStatus.cancelled;
    tab.graphqlConnectionId = null;
    _notify();
  }

  void clearGraphqlMessages() {
    final tab = activeTab;
    if (tab == null) return;
    tab.graphqlSubscriptionMessages = [];
    tab.graphqlResponse = null;
    _notify();
  }

  // -------------------------------------------------------------------------
  // gRPC
  // -------------------------------------------------------------------------

  String _applyGrpcTlsScheme(String rawUrl, bool tlsEnabled) {
    final clean = rawUrl.trim();
    if (clean.isEmpty) return clean;
    if (clean.startsWith('https://')) {
      return tlsEnabled ? clean : 'http://${clean.substring(8)}';
    }
    if (clean.startsWith('http://')) {
      return tlsEnabled ? 'https://${clean.substring(7)}' : clean;
    }
    return tlsEnabled ? 'https://$clean' : clean;
  }

  void toggleGrpcTls() {
    final tab = activeTab;
    if (tab == null) return;
    tab.grpcTlsEnabled = !tab.grpcTlsEnabled;
    _notify();
  }

  Future<void> loadGrpcReflection() async {
    final tab = activeTab;
    if (tab == null) return;
    final item = tab.request;
    if (item is! RequestItem_Grpc) return;
    final addr = _applyGrpcTlsScheme(
      interpolateVariables(item.field0.url, workspaceStore.activeEnvMap),
      tab.grpcTlsEnabled,
    );
    if (addr.isEmpty) {
      error = 'Enter a gRPC server address before loading reflection.';
      _notify();
      return;
    }

    tab.grpcReflectionLoading = true;
    tab.grpcServices = [];
    tab.error = null;
    _notify();

    try {
      final services = await api.grpcReflect(address: addr);
      tab.grpcServices = services;
      tab.grpcCallStatus = GrpcCallStatus.idle;
      tab.grpcMessages = [];
      tab.request = RequestItem.grpc(
          copyGrpcRequest(item.field0, useReflection: true));
      tab.isDirty = true;
    } catch (e) {
      tab.grpcCallStatus = GrpcCallStatus.error;
      tab.error = e.toString();
      tab.grpcMessages = [
        StreamMessageItem(
          id: newUuid(),
          direction: 'received',
          data: e.toString(),
          timestamp: DateTime.now().toIso8601String(),
          isError: true,
          statusCode: 'ERROR',
        ),
      ];
    } finally {
      tab.grpcReflectionLoading = false;
      _notify();
    }
  }

  Future<void> loadGrpcProtoFiles(
      List<String> files, List<String> includeDirs) async {
    final tab = activeTab;
    if (tab == null) return;
    final item = tab.request;
    if (item is! RequestItem_Grpc) return;

    tab.grpcReflectionLoading = true;
    tab.error = null;
    _notify();
    try {
      final services = await api.grpcParseProto(
          files: files, includeDirs: includeDirs);
      tab.grpcServices = services;
      tab.request = RequestItem.grpc(copyGrpcRequest(
        item.field0,
        useReflection: false,
        protoFileIds: files,
      ));
      tab.isDirty = true;
    } catch (e) {
      tab.error = e.toString();
      tab.grpcCallStatus = GrpcCallStatus.error;
    } finally {
      tab.grpcReflectionLoading = false;
      _notify();
    }
  }

  void selectGrpcService(GrpcService? svc) {
    final tab = activeTab;
    if (tab == null) return;
    tab.grpcSelectedService = svc;
    tab.grpcSelectedMethod = null;
    if (svc != null && tab.request is RequestItem_Grpc) {
      final g = (tab.request as RequestItem_Grpc).field0;
      tab.request = RequestItem.grpc(
          copyGrpcRequest(g, service: svc.fullName, method: ''));
      tab.isDirty = true;
    }
    _notify();
  }

  void selectGrpcMethod(GrpcMethod? method) {
    final tab = activeTab;
    if (tab == null) return;
    tab.grpcSelectedMethod = method;
    if (method != null && tab.request is RequestItem_Grpc) {
      final g = (tab.request as RequestItem_Grpc).field0;
      final mType = switch (method.streamType) {
        GrpcStreamType.unary => GrpcMethodType.unary,
        GrpcStreamType.serverStream => GrpcMethodType.serverStreaming,
        GrpcStreamType.clientStream => GrpcMethodType.clientStreaming,
        GrpcStreamType.bidiStream => GrpcMethodType.bidirectionalStreaming,
      };
      tab.request = RequestItem.grpc(copyGrpcRequest(
        g,
        method: method.name,
        methodType: mType,
      ));
      tab.isDirty = true;
    }
    _notify();
  }

  Future<void> invokeGrpc() async {
    final tab = activeTab;
    if (tab == null) return;
    final item = tab.request;
    if (item is! RequestItem_Grpc) return;
    final g = item.field0;
    if (g.url.trim().isEmpty || g.service.isEmpty || g.method.isEmpty) {
      error = 'gRPC invoke needs a URL, a service, and a method.';
      _notify();
      return;
    }

    final isStreaming = g.methodType != GrpcMethodType.unary;
    tab.grpcCallStatus =
        isStreaming ? GrpcCallStatus.streaming : GrpcCallStatus.invoking;
    tab.grpcMessages = [];
    tab.grpcLastLatencyMs = null;
    tab.grpcConnectionId = null;
    tab.grpcResponseMetadata = {};
    tab.grpcResponseStatus = null;
    tab.error = null;

    if ((g.methodType == GrpcMethodType.clientStreaming ||
            g.methodType == GrpcMethodType.bidirectionalStreaming) &&
        g.message.trim().isNotEmpty &&
        g.message.trim() != '{}') {
      tab.grpcMessages.add(StreamMessageItem(
        id: newUuid(),
        direction: 'sent',
        data: g.message,
        timestamp: DateTime.now().toIso8601String(),
      ));
    }
    _notify();

    try {
      final resolvedUrl = _applyGrpcTlsScheme(
        interpolateVariables(g.url, workspaceStore.activeEnvMap),
        tab.grpcTlsEnabled,
      );
      final reqWithTls = copyGrpcRequest(g, url: resolvedUrl);
      final res = await api.grpcInvokeDto(request: reqWithTls);
      final metaMap = {for (final e in res.metadata) e.$1: e.$2};
      tab.grpcLastLatencyMs = res.timeMs.toInt();
      tab.grpcResponseMetadata = {...tab.grpcResponseMetadata, ...metaMap};
      tab.grpcResponseStatus = (code: res.status, text: res.statusText);

      if (isStreaming) {
        final cid = metaMap['x-veyak-connection-id'];
        tab.grpcConnectionId = cid;
        tab.grpcCallStatus = GrpcCallStatus.streaming;
        if (cid != null) _drainPendingEvents(cid);
      } else {
        final isErr = res.status != 0;
        tab.grpcCallStatus =
            isErr ? GrpcCallStatus.error : GrpcCallStatus.ok;
        tab.grpcMessages = [
          StreamMessageItem(
            id: newUuid(),
            direction: 'received',
            data: res.message,
            timestamp: DateTime.now().toIso8601String(),
            statusCode: res.statusText,
            latencyMs: res.timeMs.toInt(),
            isError: isErr,
          ),
        ];
      }
      _notify();
    } catch (e) {
      tab.grpcCallStatus = GrpcCallStatus.error;
      tab.grpcConnectionId = null;
      tab.grpcResponseStatus = (code: 2, text: 'ERROR');
      tab.error = e.toString();
      tab.grpcMessages = [
        StreamMessageItem(
          id: newUuid(),
          direction: 'received',
          data: e.toString(),
          timestamp: DateTime.now().toIso8601String(),
          isError: true,
          statusCode: 'ERROR',
        ),
      ];
      _notify();
    }
  }

  Future<void> sendGrpcMessage(String message) async {
    final tab = activeTab;
    if (tab == null || tab.grpcConnectionId == null) return;
    final resolvedMsg =
        interpolateVariables(message, workspaceStore.activeEnvMap);
    try {
      await api.grpcSendMessage(
          connectionId: tab.grpcConnectionId!, message: resolvedMsg);
    } catch (e) {
      tab.grpcMessages = [
        ...tab.grpcMessages,
        StreamMessageItem(
          id: newUuid(),
          direction: 'received',
          data: 'Error sending message: $e',
          timestamp: DateTime.now().toIso8601String(),
          isError: true,
          statusCode: 'ERROR',
        ),
      ];
      _notify();
    }
  }

  Future<void> cancelGrpcCall() async {
    final tab = activeTab;
    if (tab == null) return;
    final cid = tab.grpcConnectionId;
    if (cid != null) {
      _cancelledGrpcCids.add(cid);
      try {
        await api.grpcCancel(connectionId: cid);
      } catch (_) {}
    }
    tab.grpcCallStatus = GrpcCallStatus.cancelled;
    tab.grpcConnectionId = null;
    tab.grpcResponseStatus = (code: 1, text: 'CANCELLED');
    _notify();
  }

  void clearGrpcMessages() {
    final tab = activeTab;
    if (tab == null) return;
    tab.grpcMessages = [];
    tab.grpcLastLatencyMs = null;
    tab.grpcResponseMetadata = {};
    tab.grpcResponseStatus = null;
    _notify();
  }

  // -------------------------------------------------------------------------
  // History
  // -------------------------------------------------------------------------

  Future<void> fetchHistory() async {
    try {
      historyEntries =
          await api.listHistory(limit: PlatformInt64Util.from(100));
      _notify();
    } catch (_) {}
  }

  Future<void> fetchRequestHistory(String reqId) async {
    if (reqId.startsWith('new-')) return;
    try {
      requestHistoryCache[reqId] = await api.listRequestHistory(
        requestId: reqId,
        limit: PlatformInt64Util.from(50),
      );
      _notify();
    } catch (_) {}
  }

  Future<void> clearHistory() async {
    try {
      await api.clearHistory();
      historyEntries = const [];
      requestHistoryCache.clear();
      _notify();
    } catch (_) {}
  }

  Future<void> deleteHistoryEntry(String id) async {
    try {
      await api.deleteHistoryEntry(id: id);
      historyEntries = historyEntries.where((e) => e.id != id).toList();
      requestHistoryCache.updateAll(
          (_, list) => list.where((e) => e.id != id).toList());
      _notify();
    } catch (_) {}
  }

  Future<void> clearRequestHistory(String reqId) async {
    try {
      await api.clearRequestHistory(requestId: reqId);
      requestHistoryCache[reqId] = const [];
      historyEntries =
          historyEntries.where((e) => e.requestId != reqId).toList();
      _notify();
    } catch (_) {}
  }

  void selectHistoryEntry(HistoryEntry? entry) {
    final tab = activeTab;
    if (tab == null) return;
    tab.activeHistoryEntry = entry;
    _notify();
  }

  Future<void> openHistoryEntry(HistoryEntry entry) async {
    final rid = entry.requestId;
    if (rid != null && rid.isNotEmpty) {
      for (final tree in workspaceStore.allWorkspaceTrees) {
        for (final req in collectAllRequests(tree)) {
          if (requestId(req) == rid) {
            openRequest(req);
            activeTab?.activeHistoryEntry = entry;
            isHistoryOpen = false;
            _notify();
            return;
          }
        }
      }
      try {
        final fetched = await api.getRequest(requestid: rid);
        openRequest(fetched);
        activeTab?.activeHistoryEntry = entry;
        isHistoryOpen = false;
        _notify();
        return;
      } catch (_) {}
    }

    // Fallback: open ephemeral tab populated with the history URL/method & snapshot
    final req = RequestItem.http(
      ApiRequest(
        id: 'hist-${entry.id}',
        collectionId: '',
        folderId: null,
        sortOrder: PlatformInt64Util.from(0),
        name: entry.name ?? entry.url,
        method: entry.method,
        url: entry.url,
        params: const [],
        headers: const [],
        cookies: const [],
        auth: emptyAuthConfig(),
        body: emptyRequestBody(),
      ),
    );
    openRequest(req);
    activeTab?.activeHistoryEntry = entry;
    isHistoryOpen = false;
    _notify();
  }
}
