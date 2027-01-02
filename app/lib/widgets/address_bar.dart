import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';

/// Dispatches the primary action for the active tab (send / connect /
/// invoke / subscribe) based on its protocol.
void sendActiveTab(VartaStore varta) {
  final tab = varta.activeTab;
  if (tab == null) return;
  switch (protocolOf(tab.request)) {
    case RequestProtocol.rest:
      varta.sendActiveRequest();
    case RequestProtocol.ws:
      if (tab.wsStatus == WsStatus.disconnected) {
        varta.connectWebSocket();
      } else {
        varta.disconnectWebSocket();
      }
    case RequestProtocol.grpc:
      if (tab.grpcCallStatus == GrpcCallStatus.streaming) {
        varta.cancelGrpcCall();
      } else {
        varta.invokeGrpc();
      }
    case RequestProtocol.graphql:
      final gql = (tab.request as RequestItem_GraphQL).field0;
      final isSub = gql.requestType == GraphQlRequestType.subscription ||
          gql.query.trimLeft().toLowerCase().startsWith('subscription');
      if (isSub) {
        if (tab.graphqlCallStatus == GraphQlCallStatus.streaming) {
          varta.cancelGraphqlSubscription();
        } else {
          varta.subscribeGraphql();
        }
      } else {
        varta.invokeGraphql();
      }
  }
}

/// Fresh Studio address bar — protocol-aware method picker, env-highlighted
/// URL field and the primary action button.
class StudioAddressBar extends StatefulWidget {
  final RequestTabState tab;
  final VoidCallback? onOpenGraphQlDocs;

  const StudioAddressBar({
    super.key,
    required this.tab,
    this.onOpenGraphQlDocs,
  });

  @override
  State<StudioAddressBar> createState() => _StudioAddressBarState();
}

class _StudioAddressBarState extends State<StudioAddressBar> {
  late final SyntaxTextEditingController _urlController;
  late String _lastStoreUrl;

  @override
  void initState() {
    super.initState();
    _lastStoreUrl = requestUrl(widget.tab.request);
    _urlController = SyntaxTextEditingController(
      text: _lastStoreUrl,
      highlightEnvOnly: true,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final tab = widget.tab;
    final proto = protocolOf(tab.request);
    _urlController.tokens = t;

    // Keep the field in sync when the request changes externally
    // (e.g. a history entry was opened into this tab). Deferred to
    // post-frame: mutating the controller mid-build notifies listeners
    // during layout and trips semantics assertions.
    final storeUrl = requestUrl(tab.request);
    if (storeUrl != _lastStoreUrl) {
      _lastStoreUrl = storeUrl;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _urlController.text != storeUrl) {
          _urlController.text = storeUrl;
        }
      });
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(bottom: BorderSide(color: t.borderMuted)),
      ),
      child: Row(
        children: [
          _MethodPicker(tab: tab, proto: proto),
          const SizedBox(width: 8),
          Expanded(
            child: _UrlField(
              controller: _urlController,
              hint: switch (proto) {
                RequestProtocol.rest => 'https://api.example.com/resource',
                RequestProtocol.ws => 'wss://echo.websocket.org',
                RequestProtocol.grpc => 'grpc://localhost:50051',
                RequestProtocol.graphql =>
                  'https://api.example.com/graphql',
              },
              onChanged: (v) {
                _lastStoreUrl = v;
                varta.updateActiveRequest(
                  (current) => withRequestUrl(current, v),
                );
              },
              onSubmitted: (_) => sendActiveTab(varta),
            ),
          ),
          const SizedBox(width: 8),
          _PrimaryAction(tab: tab, proto: proto),
          const SizedBox(width: 4),
          StudioIconButton(
            icon: CupertinoIcons.square_arrow_down,
            tooltip: 'Save (Ctrl+S)',
            onTap: () => varta.saveActiveRequest(),
          ),
          if (proto == RequestProtocol.graphql)
            StudioIconButton(
              icon: CupertinoIcons.doc_text,
              tooltip: 'Schema docs',
              onTap: widget.onOpenGraphQlDocs,
            ),
        ],
      ),
    );
  }
}

class _MethodPicker extends StatelessWidget {
  final RequestTabState tab;
  final RequestProtocol proto;
  const _MethodPicker({required this.tab, required this.proto});

  static const _restMethods = [
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'OPTIONS',
    'HEAD',
    'QUERY',
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();

    if (proto == RequestProtocol.ws) {
      return const MethodBadge(label: 'WS', filled: true);
    }
    if (proto == RequestProtocol.grpc) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MethodBadge(label: 'GRPC', filled: true),
          const SizedBox(width: 4),
          StudioIconButton(
            icon: tab.grpcTlsEnabled
                ? CupertinoIcons.lock_fill
                : CupertinoIcons.lock_open,
            tooltip: tab.grpcTlsEnabled ? 'TLS enabled' : 'TLS disabled',
            size: 24,
            color: tab.grpcTlsEnabled ? t.success : t.textMuted,
            onTap: () => varta.toggleGrpcTls(),
          ),
        ],
      );
    }
    if (proto == RequestProtocol.graphql) {
      final gql = (tab.request as RequestItem_GraphQL).field0;
      final label = switch (gql.requestType) {
        GraphQlRequestType.query => 'QUERY',
        GraphQlRequestType.mutation => 'MUTATION',
        GraphQlRequestType.subscription => 'SUB',
      };
      return Builder(
        builder: (ctx) => GestureDetector(
          onTap: () => showStudioMenu(ctx, [
            for (final (type, name) in [
              (GraphQlRequestType.query, 'Query'),
              (GraphQlRequestType.mutation, 'Mutation'),
              (GraphQlRequestType.subscription, 'Subscription'),
            ])
              StudioMenuItem(
                label: name,
                icon: gql.requestType == type
                    ? CupertinoIcons.checkmark
                    : CupertinoIcons.circle,
                onTap: () => varta.updateActiveRequest(
                  (current) => RequestItem.graphQl(
                    copyGraphQlRequest(
                        (current as RequestItem_GraphQL).field0,
                        requestType: type),
                  ),
                ),
              ),
          ]),
          child: _PickerShell(label: label, color: t.methodGraphql),
        ),
      );
    }

    // REST
    final http = (tab.request as RequestItem_Http).field0;
    final label = httpMethodLabel(http.method);
    return Builder(
      builder: (ctx) => GestureDetector(
        onTap: () => showStudioMenu(ctx, [
          for (final m in _restMethods)
            StudioMenuItem(
              label: m,
              icon: m == label
                  ? CupertinoIcons.checkmark
                  : CupertinoIcons.circle,
              onTap: () => varta.updateActiveRequest(
                (current) => RequestItem.http(
                  copyApiRequest((current as RequestItem_Http).field0,
                      method: httpMethodFromLabel(m)),
                ),
              ),
            ),
        ]),
        child: _PickerShell(label: label, color: t.methodColor(label)),
      ),
    );
  }
}

class _PickerShell extends StatefulWidget {
  final String label;
  final Color color;
  const _PickerShell({required this.label, required this.color});

  @override
  State<_PickerShell> createState() => _PickerShellState();
}

class _PickerShellState extends State<_PickerShell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: _hover ? t.panelRaised : t.bg,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(color: t.borderMuted),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                color: widget.color,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(width: 5),
            Icon(CupertinoIcons.chevron_down,
                size: 9, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}

class _UrlField extends StatefulWidget {
  final SyntaxTextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  const _UrlField({
    required this.controller,
    required this.hint,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  State<_UrlField> createState() => _UrlFieldState();
}

class _UrlFieldState extends State<_UrlField> {
  final FocusNode _focus = FocusNode();
  OverlayEntry? _suggestions;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      setState(() {});
      if (!_focus.hasFocus) {
        // Delay so a tap on a suggestion lands before dismissal.
        Future.delayed(const Duration(milliseconds: 120), _hideSuggestions);
      } else {
        _refreshSuggestions();
      }
    });
    widget.controller.addListener(_refreshSuggestions);
  }

  @override
  void dispose() {
    _hideSuggestions();
    _focus.dispose();
    super.dispose();
  }

  /// The `{{partial` token currently being typed, if any.
  String? get _activeToken {
    if (!_focus.hasFocus) return null;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    if (!sel.isValid || !sel.isCollapsed) return null;
    final before = text.substring(0, sel.start.clamp(0, text.length));
    final m = RegExp(r'\{\{([A-Za-z0-9_.-]*)$').firstMatch(before);
    return m?.group(1);
  }

  void _refreshSuggestions() {
    // Deferred: this runs from controller listeners that can fire during
    // build/layout, and overlay mutations must not happen in that phase.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final partial = _activeToken;
      if (partial == null) {
        _hideSuggestions();
        return;
      }
      final env = context.read<WorkspaceStore>().activeEnvMap;
      final matches = env.keys
          .where((k) => k.toLowerCase().contains(partial.toLowerCase()))
          .take(6)
          .toList();
      if (matches.isEmpty) {
        _hideSuggestions();
        return;
      }
      _showSuggestions(matches);
    });
  }

  void _insertVariable(String key) {
    final c = widget.controller;
    final sel = c.selection;
    final text = c.text;
    final caret = sel.start.clamp(0, text.length);
    final before = text.substring(0, caret);
    final m = RegExp(r'\{\{([A-Za-z0-9_.-]*)$').firstMatch(before);
    if (m == null) return;
    final start = caret - m.group(0)!.length;
    final after = text.substring(caret);
    // Avoid doubling the closing braces if they are already typed.
    final suffix = after.startsWith('}}') ? after.substring(2) : after;
    final inserted = '{{$key}}';
    c.value = TextEditingValue(
      text: text.substring(0, start) + inserted + suffix,
      selection:
          TextSelection.collapsed(offset: start + inserted.length),
    );
    widget.onChanged(c.text);
    _hideSuggestions();
  }

  List<String> _currentMatches = const [];

  void _showSuggestions(List<String> matches) {
    _currentMatches = matches;
    _hideSuggestions();
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final pos = box.localToGlobal(Offset.zero);
    final t = context.studio;
    _suggestions = OverlayEntry(
      builder: (_) => Positioned(
        left: pos.dx,
        top: pos.dy + box.size.height + 4,
        width: box.size.width.clamp(180.0, 320.0),
        child: Container(
          decoration: BoxDecoration(
            color: t.panelRaised,
            borderRadius: BorderRadius.circular(t.radiusMd),
            border: Border.all(color: t.border, width: 1.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0xAA000000),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final key in matches)
                _SuggestionTile(
                  name: key,
                  onTap: () => _insertVariable(key),
                ),
            ],
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_suggestions!);
  }

  void _hideSuggestions() {
    _currentMatches = const [];
    _suggestions?.remove();
    _suggestions = null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final focused = _focus.hasFocus;
    final style = t.monoStyle.copyWith(fontSize: 12.5);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: focused ? t.primary : t.borderMuted),
      ),
      child: Stack(
        children: [
          Focus(
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent || _currentMatches.isEmpty) {
                return KeyEventResult.ignored;
              }
              if (event.logicalKey == LogicalKeyboardKey.enter ||
                  event.logicalKey == LogicalKeyboardKey.tab) {
                // Suggestions open: Enter/Tab completes the variable
                // instead of sending the request.
                _insertVariable(_currentMatches.first);
                return KeyEventResult.handled;
              }
              if (event.logicalKey == LogicalKeyboardKey.escape) {
                _hideSuggestions();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: EditableText(
              controller: widget.controller,
              focusNode: _focus,
              style: style,
              cursorColor: t.primary,
              backgroundCursorColor: t.textMuted,
              selectionColor: t.primary.withAlpha(70),
              maxLines: 1,
              onChanged: (v) {
                widget.onChanged(v);
                _refreshSuggestions();
              },
              onSubmitted: widget.onSubmitted,
            ),
          ),
          if (widget.controller.text.isEmpty)
            IgnorePointer(
              child: Text(
                widget.hint,
                style: style.copyWith(color: t.textMuted),
              ),
            ),
        ],
      ),
    );
  }
}

class _SuggestionTile extends StatefulWidget {
  final String name;
  final VoidCallback onTap;
  const _SuggestionTile({required this.name, required this.onTap});

  @override
  State<_SuggestionTile> createState() => _SuggestionTileState();
}

class _SuggestionTileState extends State<_SuggestionTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          color: _hover ? t.primary.withAlpha(22) : null,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            children: [
              Icon(CupertinoIcons.tag,
                  size: 12, color: t.primaryHover),
              const SizedBox(width: 8),
              Text(
                widget.name,
                style: t.monoStyle.copyWith(
                  fontSize: 11.5,
                  color: t.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrimaryAction extends StatelessWidget {
  final RequestTabState tab;
  final RequestProtocol proto;
  const _PrimaryAction({required this.tab, required this.proto});

  @override
  Widget build(BuildContext context) {
    final varta = context.read<VartaStore>();

    final (label, icon, busy, danger) = switch (proto) {
      RequestProtocol.rest => (
          'Send',
          CupertinoIcons.paperplane_fill,
          tab.isSending,
          false,
        ),
      RequestProtocol.ws => switch (tab.wsStatus) {
          WsStatus.disconnected => (
              'Connect',
              CupertinoIcons.bolt_fill,
              false,
              false,
            ),
          WsStatus.connecting => (
              'Connecting',
              CupertinoIcons.bolt,
              true,
              false,
            ),
          WsStatus.connected => (
              'Disconnect',
              CupertinoIcons.bolt_slash,
              false,
              true,
            ),
        },
      RequestProtocol.grpc => switch (tab.grpcCallStatus) {
          GrpcCallStatus.streaming => (
              'Cancel',
              CupertinoIcons.stop_fill,
              false,
              true,
            ),
          GrpcCallStatus.invoking => (
              'Invoking',
              CupertinoIcons.arrow_left_right,
              true,
              false,
            ),
          _ => ('Invoke', CupertinoIcons.play_fill, false, false),
        },
      RequestProtocol.graphql => switch (tab.graphqlCallStatus) {
          GraphQlCallStatus.streaming => (
              'Cancel',
              CupertinoIcons.stop_fill,
              false,
              true,
            ),
          GraphQlCallStatus.sending => (
              'Sending',
              CupertinoIcons.hexagon,
              true,
              false,
            ),
          _ => ('Run', CupertinoIcons.play_fill, false, false),
        },
    };

    return StudioButton(
      label: label,
      icon: icon,
      busy: busy,
      kind: danger ? StudioButtonKind.danger : StudioButtonKind.primary,
      onPressed: () => sendActiveTab(varta),
    );
  }
}
