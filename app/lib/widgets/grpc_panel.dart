import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';
import 'auth_editor.dart';
import 'code_editor.dart';
import 'key_value_table.dart';

enum _GrpcSection { message, metadata, auth }

/// Fresh Studio gRPC request panel — reflection/proto service browser,
/// method picker, message editor, metadata and auth.
class GrpcRequestPanel extends StatefulWidget {
  final RequestTabState tab;
  const GrpcRequestPanel({super.key, required this.tab});

  @override
  State<GrpcRequestPanel> createState() => _GrpcRequestPanelState();
}

class _GrpcRequestPanelState extends State<GrpcRequestPanel> {
  _GrpcSection _section = _GrpcSection.message;

  Future<void> _pickProtoFiles(VartaStore varta) async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: 'Select .proto files',
      type: FileType.custom,
      allowedExtensions: ['proto'],
      allowMultiple: true,
    );
    if (result == null) return;
    final paths =
        result.files.map((f) => f.path).whereType<String>().toList();
    if (paths.isNotEmpty) {
      await varta.loadGrpcProtoFiles(paths, const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final tab = widget.tab;
    final grpc = (tab.request as RequestItem_Grpc).field0;

    void update(GrpcRequest Function(GrpcRequest) fn) {
      varta.updateActiveRequest(
        (current) =>
            RequestItem.grpc(fn((current as RequestItem_Grpc).field0)),
      );
    }

    return Container(
      decoration: BoxDecoration(color: t.panel),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Service discovery row
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Expanded(child: _ServicePicker(tab: tab)),
                const SizedBox(width: 8),
                Expanded(child: _MethodPicker(tab: tab)),
                const SizedBox(width: 8),
                StudioIconButton(
                  icon: CupertinoIcons.arrow_clockwise,
                  tooltip: 'Load via server reflection',
                  onTap: tab.grpcReflectionLoading
                      ? null
                      : () => varta.loadGrpcReflection(),
                ),
                StudioIconButton(
                  icon: CupertinoIcons.doc_text,
                  tooltip: 'Load .proto files',
                  onTap: () => _pickProtoFiles(varta),
                ),
              ],
            ),
          ),
          // Loaded proto files
          if (grpc.protoFileIds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final path in grpc.protoFileIds)
                    _ProtoFileChip(
                      path: path,
                      onRemove: () => update(
                        (r) => copyGrpcRequest(
                          r,
                          protoFileIds: r.protoFileIds
                              .where((p) => p != path)
                              .toList(),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
            child: StudioUnderlineTabs<_GrpcSection>(
              options: const [
                (_GrpcSection.message, 'Message'),
                (_GrpcSection.metadata, 'Metadata'),
                (_GrpcSection.auth, 'Auth'),
              ],
              selected: _section,
              onSelect: (s) => setState(() => _section = s),
            ),
          ),
          Container(height: 1, color: t.borderMuted),
          Expanded(
            child: switch (_section) {
              _GrpcSection.message => Padding(
                  padding: const EdgeInsets.all(12),
                  child: CodeEditor(
                    key: const ValueKey('grpc_message'),
                    initialText: grpc.message,
                    language: CodeLanguage.json,
                    expands: true,
                    hint: '{\n  \n}',
                    onChanged: (v) =>
                        update((r) => copyGrpcRequest(r, message: v)),
                  ),
                ),
              _GrpcSection.metadata => SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: KeyValueEditor(
                    rows: grpc.metadata,
                    keyHint: 'metadata key',
                    valueHint: 'value',
                    onChanged: (rows) =>
                        update((r) => copyGrpcRequest(r, metadata: rows)),
                  ),
                ),
              _GrpcSection.auth => SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: AuthEditor(
                    auth: grpc.auth,
                    onChanged: (a) =>
                        update((r) => copyGrpcRequest(r, auth: a)),
                  ),
                ),
            },
          ),
          // Streaming composer for client/bidi streams
          if (tab.grpcCallStatus == GrpcCallStatus.streaming)
            _StreamComposer(tab: tab),
        ],
      ),
    );
  }
}

class _ProtoFileChip extends StatelessWidget {
  final String path;
  final VoidCallback onRemove;
  const _ProtoFileChip({required this.path, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final name = path.split(RegExp(r'[/\\]')).last;
    return Container(
      padding: const EdgeInsets.only(left: 8, right: 2, top: 2, bottom: 2),
      decoration: BoxDecoration(
        color: t.methodGrpc.withAlpha(20),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.methodGrpc.withAlpha(90)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.doc_text, size: 11, color: t.methodGrpc),
          const SizedBox(width: 5),
          Text(
            name,
            style: TextStyle(
              color: t.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          StudioIconButton(
            icon: CupertinoIcons.xmark,
            size: 20,
            tooltip: 'Remove proto file',
            onTap: onRemove,
          ),
        ],
      ),
    );
  }
}

class _ServicePicker extends StatelessWidget {
  final RequestTabState tab;
  const _ServicePicker({required this.tab});

  @override
  Widget build(BuildContext context) {
    final varta = context.read<VartaStore>();
    final selected = tab.grpcSelectedService;

    return Builder(
      builder: (ctx) => GestureDetector(
        onTap: tab.grpcServices.isEmpty
            ? null
            : () => showStudioMenu(ctx, [
                  for (final svc in tab.grpcServices)
                    StudioMenuItem(
                      label: svc.fullName,
                      icon: svc.fullName == selected?.fullName
                          ? CupertinoIcons.checkmark
                          : CupertinoIcons.circle,
                      onTap: () => varta.selectGrpcService(svc),
                    ),
                ], width: 320),
        child: _PickerBox(
          label: selected?.fullName ??
              (tab.grpcServices.isEmpty
                  ? 'Load services (reflection / .proto)'
                  : 'Select service'),
          muted: selected == null,
        ),
      ),
    );
  }
}

class _MethodPicker extends StatelessWidget {
  final RequestTabState tab;
  const _MethodPicker({required this.tab});

  @override
  Widget build(BuildContext context) {
    final varta = context.read<VartaStore>();
    final svc = tab.grpcSelectedService;
    final selected = tab.grpcSelectedMethod;

    return Builder(
      builder: (ctx) => GestureDetector(
        onTap: svc == null
            ? null
            : () => showStudioMenu(ctx, [
                  for (final m in svc.methods)
                    StudioMenuItem(
                      label: '${m.name}  ·  ${_streamLabel(m.streamType)}',
                      icon: m.fullName == selected?.fullName
                          ? CupertinoIcons.checkmark
                          : CupertinoIcons.circle,
                      onTap: () => varta.selectGrpcMethod(m),
                    ),
                ], width: 320),
        child: _PickerBox(
          label: selected?.name ?? 'Select method',
          muted: selected == null,
        ),
      ),
    );
  }

  String _streamLabel(GrpcStreamType type) => switch (type) {
        GrpcStreamType.unary => 'unary',
        GrpcStreamType.serverStream => 'server stream',
        GrpcStreamType.clientStream => 'client stream',
        GrpcStreamType.bidiStream => 'bidi stream',
      };
}

class _PickerBox extends StatefulWidget {
  final String label;
  final bool muted;
  const _PickerBox({required this.label, this.muted = false});

  @override
  State<_PickerBox> createState() => _PickerBoxState();
}

class _PickerBoxState extends State<_PickerBox> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: _hover ? t.panelRaised : t.bg,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(color: t.borderMuted),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.monoStyle.copyWith(
                  fontSize: 11.5,
                  color: widget.muted ? t.textMuted : t.textPrimary,
                ),
              ),
            ),
            Icon(CupertinoIcons.chevron_down, size: 9, color: t.textMuted),
          ],
        ),
      ),
    );
  }
}

class _StreamComposer extends StatefulWidget {
  final RequestTabState tab;
  const _StreamComposer({required this.tab});

  @override
  State<_StreamComposer> createState() => _StreamComposerState();
}

class _StreamComposerState extends State<_StreamComposer> {
  final GlobalKey<CodeEditorState> _composerKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();
    return Container(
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
              hint: '{ "stream message": "…" }',
            ),
          ),
          const SizedBox(width: 10),
          StudioButton(
            label: 'Push',
            icon: CupertinoIcons.arrow_up_circle_fill,
            kind: StudioButtonKind.primary,
            onPressed: () {
              final text = _composerKey.currentState?.text ?? '';
              if (text.trim().isNotEmpty) {
                varta.sendGrpcMessage(text);
              }
            },
          ),
        ],
      ),
    );
  }
}
