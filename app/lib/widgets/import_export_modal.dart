import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';

String _formatLabel(ImportFormat f) => switch (f) {
      ImportFormat.auto => 'Auto-detect',
      ImportFormat.postman => 'Postman',
      ImportFormat.postmanEnvironment => 'Postman environment',
      ImportFormat.insomnia => 'Insomnia',
      ImportFormat.yaak => 'Yaak',
      ImportFormat.veyak => 'Veyak',
    };

String _exportFormatLabel(ExportFormat f) => switch (f) {
      ExportFormat.postman => 'Postman',
      ExportFormat.insomnia => 'Insomnia',
      ExportFormat.yaak => 'Yaak',
      ExportFormat.veyak => 'Veyak',
    };

/// Fresh Studio import modal — paste content or pick a file.
class ImportModal extends StatefulWidget {
  const ImportModal({super.key});

  @override
  State<ImportModal> createState() => _ImportModalState();
}

class _ImportModalState extends State<ImportModal> {
  final TextEditingController _content = TextEditingController();
  ImportFormat _format = ImportFormat.auto;
  bool _busy = false;
  ImportSummary? _summary;
  String? _error;

  @override
  void dispose() {
    _content.dispose();
    super.dispose();
  }

  Future<void> _run(Future<ImportSummary> Function() op) async {
    setState(() {
      _busy = true;
      _error = null;
      _summary = null;
    });
    try {
      final summary = await op();
      setState(() => _summary = summary);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.read<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final target = varta.importTargetCollectionId;

    return StudioModal(
      title: 'Import',
      width: 560,
      onClose: () => varta.closeImportModal(),
      actions: [
        StudioButton(
          label: 'Close',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: () => varta.closeImportModal(),
        ),
        const SizedBox(width: 8),
        StudioButton(
          label: 'Import pasted content',
          kind: StudioButtonKind.primary,
          compact: true,
          busy: _busy,
          onPressed: _content.text.trim().isEmpty
              ? null
              : () => _run(() => ws.importDataContent(
                    _content.text,
                    format:
                        _format == ImportFormat.auto ? null : _format,
                    targetCollectionId: target,
                  )),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Builder(
                  builder: (ctx) => GestureDetector(
                    onTap: () => showStudioMenu(ctx, [
                      for (final f in ImportFormat.values)
                        StudioMenuItem(
                          label: _formatLabel(f),
                          icon: f == _format
                              ? CupertinoIcons.checkmark
                              : CupertinoIcons.circle,
                          onTap: () => setState(() => _format = f),
                        ),
                    ]),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: t.bg,
                        borderRadius: BorderRadius.circular(t.radiusMd),
                        border: Border.all(color: t.borderMuted),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _formatLabel(_format),
                              style: TextStyle(
                                color: t.textPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(CupertinoIcons.chevron_down,
                              size: 9, color: t.textMuted),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Choose file…',
                icon: CupertinoIcons.folder_open,
                kind: StudioButtonKind.ghost,
                compact: true,
                onPressed: _busy
                    ? null
                    : () async {
                        final file = await FilePicker.pickFile();
                        final path = file?.path;
                        if (path == null) return;
                        await _run(() => ws.importFileContent(
                              path,
                              format: _format == ImportFormat.auto
                                  ? null
                                  : _format,
                              targetCollectionId: target,
                            ));
                      },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            constraints: const BoxConstraints(minHeight: 140),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(color: t.borderMuted),
            ),
            child: EditableText(
              controller: _content,
              focusNode: FocusNode(),
              style: t.monoStyle.copyWith(fontSize: 11.5),
              cursorColor: t.primary,
              backgroundCursorColor: t.textMuted,
              selectionColor: t.primary.withAlpha(70),
              maxLines: null,
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: t.error, fontSize: 11.5)),
          ],
          if (_summary != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.success.withAlpha(18),
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.success.withAlpha(90)),
              ),
              child: Text(
                'Imported ${_summary!.collectionsCount} collections, '
                '${_summary!.foldersCount} folders, '
                '${_summary!.requestsCount} requests, '
                '${_summary!.environmentsCount} environments.'
                '${_summary!.warnings.isEmpty ? '' : '\nWarnings: ${_summary!.warnings.join(', ')}'}',
                style: TextStyle(color: t.success, fontSize: 11.5),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fresh Studio export modal — pick a format, copy the generated document.
class ExportModal extends StatefulWidget {
  const ExportModal({super.key});

  @override
  State<ExportModal> createState() => _ExportModalState();
}

class _ExportModalState extends State<ExportModal> {
  ExportFormat _format = ExportFormat.postman;
  bool _busy = false;
  String? _output;
  String? _error;
  bool _copied = false;

  String _exportFileName() {
    final varta = context.read<VartaStore>();
    final target = varta.exportModalTarget;
    final ext = _format == ExportFormat.postman ? 'postman.json' : 'json';
    final base = switch (target?.kind) {
      ExportTargetKind.collection => 'collection',
      ExportTargetKind.environment => 'environment',
      _ => 'workspace',
    };
    return 'veyak-$base-$ext';
  }

  Future<void> _run() async {
    final ws = context.read<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final target = varta.exportModalTarget;

    setState(() {
      _busy = true;
      _error = null;
      _output = null;
      _copied = false;
    });
    try {
      final String content;
      if (target == null || target.kind == ExportTargetKind.workspace) {
        content = await ws.exportWorkspaceContent(_format);
      } else if (target.kind == ExportTargetKind.collection &&
          target.id != null) {
        content = await ws.exportCollectionContent(target.id!, _format);
      } else if (target.kind == ExportTargetKind.environment &&
          target.id != null) {
        content = await ws.exportEnvironmentContent(target.id!, _format);
      } else {
        content = await ws.exportWorkspaceContent(_format);
      }
      setState(() => _output = content);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();

    return StudioModal(
      title: 'Export',
      width: 560,
      onClose: () => varta.closeExportModal(),
      actions: [
        StudioButton(
          label: 'Close',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: () => varta.closeExportModal(),
        ),
        const SizedBox(width: 8),
        if (_output != null) ...[
          StudioButton(
            label: _copied ? 'Copied!' : 'Copy to clipboard',
            icon: CupertinoIcons.doc_on_clipboard,
            kind: StudioButtonKind.primary,
            compact: true,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _output!));
              setState(() => _copied = true);
            },
          ),
          const SizedBox(width: 8),
          StudioButton(
            label: 'Save to file…',
            icon: CupertinoIcons.tray_arrow_down,
            kind: StudioButtonKind.ghost,
            compact: true,
            onPressed: () async {
              await FilePicker.saveFile(
                dialogTitle: 'Export',
                fileName: _exportFileName(),
                bytes: Uint8List.fromList(utf8.encode(_output!)),
              );
            },
          ),
        ] else
          StudioButton(
            label: 'Generate',
            kind: StudioButtonKind.primary,
            compact: true,
            busy: _busy,
            onPressed: _run,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final f in ExportFormat.values)
                StudioChip(
                  label: _exportFormatLabel(f),
                  selected: f == _format,
                  onTap: () => setState(() {
                    _format = f;
                    _output = null;
                  }),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: t.error, fontSize: 11.5)),
          ],
          if (_output != null) ...[
            const SizedBox(height: 10),
            Container(
              constraints: const BoxConstraints(maxHeight: 260),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.borderMuted),
              ),
              child: SingleChildScrollView(
                child: StudioSelectableText(
                  _output!,
                  style: t.monoStyle
                      .copyWith(fontSize: 10.5, color: t.textSecondary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
