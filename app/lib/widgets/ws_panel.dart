import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';
import 'code_editor.dart';
import 'key_value_table.dart';
import 'stream_timeline.dart';

enum _WsSection { messages, headers, saved }

/// Fresh Studio WebSocket workspace — full-width panel with connection
/// status, live message log, composer and saved messages.
class WebSocketWorkspace extends StatefulWidget {
  final RequestTabState tab;
  const WebSocketWorkspace({super.key, required this.tab});

  @override
  State<WebSocketWorkspace> createState() => _WebSocketWorkspaceState();
}

class _WebSocketWorkspaceState extends State<WebSocketWorkspace> {
  _WsSection _section = _WsSection.messages;
  final GlobalKey<CodeEditorState> _composerKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final tab = widget.tab;
    final http = (tab.request as RequestItem_Http).field0;
    final connected = tab.wsStatus == WsStatus.connected;

    return Container(
      decoration: BoxDecoration(color: t.panel),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Status + section tabs
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(
              children: [
                _WsStatusPill(status: tab.wsStatus),
                const SizedBox(width: 12),
                Expanded(
                  child: StudioUnderlineTabs<_WsSection>(
                    options: [
                      (_WsSection.messages,
                          'Messages (${tab.wsMessages.length})'),
                      (_WsSection.headers, 'Headers'),
                      (_WsSection.saved,
                          'Saved (${tab.wsSavedMessages.length})'),
                    ],
                    selected: _section,
                    onSelect: (s) => setState(() => _section = s),
                  ),
                ),
                StudioSegmented<WsProtocol>(
                  options: const [
                    (WsProtocol.raw, 'Raw'),
                    (WsProtocol.graphqlWs, 'GraphQL-WS'),
                  ],
                  selected: tab.wsProtocol,
                  onSelect: (p) => varta.setWsProtocol(p),
                ),
                const SizedBox(width: 8),
                StudioIconButton(
                  icon: CupertinoIcons.clear,
                  tooltip: 'Clear messages',
                  onTap:
                      tab.wsMessages.isEmpty ? null : varta.clearWsMessages,
                ),
              ],
            ),
          ),
          Container(height: 1, color: t.borderMuted, margin: const EdgeInsets.only(top: 6)),
          Expanded(
            child: switch (_section) {
              _WsSection.messages => StreamTimeline(
                  messages: tab.wsMessages,
                  emptySubtitle: 'Connect and send a message to see the live log.',
                ),
              _WsSection.headers => SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: KeyValueEditor(
                    rows: http.headers,
                    keyHint: 'header',
                    valueHint: 'value',
                    onChanged: (rows) => varta.updateActiveRequest(
                      (current) => RequestItem.http(
                        copyApiRequest(
                            (current as RequestItem_Http).field0,
                            headers: rows),
                      ),
                    ),
                  ),
                ),
              _WsSection.saved => _SavedMessages(tab: tab),
            },
          ),
          // Composer
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.panel,
              border: Border(top: BorderSide(color: t.borderMuted)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: CodeEditor(
                    key: _composerKey,
                    language: CodeLanguage.json,
                    minHeight: 44,
                    hint: connected
                        ? '{ "message": "…" }'
                        : 'Connect to start sending messages',
                  ),
                ),
                const SizedBox(width: 10),
                StudioIconButton(
                  icon: CupertinoIcons.tray_arrow_down,
                  tooltip: 'Save message',
                  onTap: () async {
                    final text = _composerKey.currentState?.text ?? '';
                    if (text.trim().isEmpty) return;
                    final name = await showStudioPrompt(
                      context,
                      title: 'Save message',
                      hint: 'Message name',
                      confirmLabel: 'Save',
                    );
                    if (name != null && name.trim().isNotEmpty) {
                      await varta.addSavedMessage(
                        requestId(tab.request),
                        name.trim(),
                        text,
                      );
                    }
                  },
                ),
                const SizedBox(width: 6),
                StudioButton(
                  label: 'Send',
                  icon: CupertinoIcons.paperplane_fill,
                  kind: StudioButtonKind.primary,
                  onPressed: connected
                      ? () {
                          final text =
                              _composerKey.currentState?.text ?? '';
                          if (text.trim().isNotEmpty) {
                            varta.sendWsMessage(text);
                          }
                        }
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WsStatusPill extends StatelessWidget {
  final WsStatus status;
  const _WsStatusPill({required this.status});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final (label, color) = switch (status) {
      WsStatus.disconnected => ('DISCONNECTED', t.textMuted),
      WsStatus.connecting => ('CONNECTING', t.warning),
      WsStatus.connected => ('CONNECTED', t.success),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withAlpha(110)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog to edit a saved WS message's name and payload.
Future<void> _editSavedMessage(
  BuildContext context,
  VartaStore varta,
  String reqId,
  WsSavedMessage msg,
) async {
  final nameController = TextEditingController(text: msg.name);
  final dataController = TextEditingController(text: msg.data);
  late OverlayEntry entry;

  void close() => entry.remove();

  entry = OverlayEntry(
    builder: (ctx) {
      final t = ctx.studio;
      return Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              onTap: close,
              child: Container(color: const Color(0xB3000000)),
            ),
          ),
          Center(
            child: Container(
              width: 460,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: t.panel,
                borderRadius: BorderRadius.circular(t.radiusLg),
                border: Border.all(color: t.border),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Edit saved message',
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  StudioField(controller: nameController, hint: 'Name'),
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(minHeight: 100),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: t.bg,
                      borderRadius: BorderRadius.circular(t.radiusMd),
                      border: Border.all(color: t.borderMuted),
                    ),
                    child: EditableText(
                      controller: dataController,
                      focusNode: FocusNode(),
                      style: t.monoStyle.copyWith(fontSize: 11.5),
                      cursorColor: t.primary,
                      backgroundCursorColor: t.textMuted,
                      selectionColor: t.primary.withAlpha(70),
                      maxLines: null,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      StudioButton(
                        label: 'Cancel',
                        kind: StudioButtonKind.ghost,
                        compact: true,
                        onPressed: close,
                      ),
                      const SizedBox(width: 8),
                      StudioButton(
                        label: 'Save',
                        kind: StudioButtonKind.primary,
                        compact: true,
                        onPressed: () {
                          varta.updateSavedMessage(
                            reqId,
                            WsSavedMessage(
                              id: msg.id,
                              name: nameController.text.trim().isEmpty
                                  ? msg.name
                                  : nameController.text.trim(),
                              data: dataController.text,
                            ),
                          );
                          close();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
  Overlay.of(context).insert(entry);
}

class _SavedMessages extends StatelessWidget {
  final RequestTabState tab;
  const _SavedMessages({required this.tab});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();
    final reqId = requestId(tab.request);
    final connected = tab.wsStatus == WsStatus.connected;

    if (tab.wsSavedMessages.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.tray,
        title: 'No saved messages',
        subtitle: 'Save frequently used messages to replay them quickly.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final msg in tab.wsSavedMessages)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(color: t.borderMuted),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        msg.name,
                        style: TextStyle(
                          color: t.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        msg.data,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.monoStyle
                            .copyWith(fontSize: 11, color: t.textMuted),
                      ),
                    ],
                  ),
                ),
                StudioButton(
                  label: 'Send',
                  compact: true,
                  kind: StudioButtonKind.ghost,
                  onPressed: connected
                      ? () => varta.sendWsMessage(msg.data)
                      : null,
                ),
                StudioIconButton(
                  icon: CupertinoIcons.pencil,
                  tooltip: 'Edit saved message',
                  size: 26,
                  onTap: () => _editSavedMessage(context, varta, reqId, msg),
                ),
                StudioIconButton(
                  icon: CupertinoIcons.trash,
                  size: 26,
                  color: t.error,
                  onTap: () => varta.deleteSavedMessage(reqId, msg.id),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
