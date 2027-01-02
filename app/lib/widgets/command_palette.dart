import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/settings_store.dart';
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

class _PaletteEntry {
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback run;
  const _PaletteEntry({
    required this.title,
    required this.run,
    this.subtitle,
    this.icon = CupertinoIcons.bolt,
  });
}

/// Fresh Studio command palette — fuzzy-ish filter over actions and every
/// request in the active workspace.
class CommandPaletteOverlay extends StatefulWidget {
  const CommandPaletteOverlay({super.key});

  @override
  State<CommandPaletteOverlay> createState() => _CommandPaletteOverlayState();
}

class _CommandPaletteOverlayState extends State<CommandPaletteOverlay> {
  final TextEditingController _search = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();
  int _selected = 0;

  /// Keep the keyboard-selected row visible while arrowing through a long
  /// list. Rows with subtitles are taller, so measure per-row.
  void _scrollToSelected(int index, List<_PaletteEntry> entries) {
    if (!_scroll.hasClients || entries.isEmpty) return;
    double rowHeight(_PaletteEntry e) => e.subtitle != null ? 50.0 : 34.0;
    var top = 0.0;
    for (var i = 0; i < index && i < entries.length; i++) {
      top += rowHeight(entries[i]);
    }
    final bottom = top + rowHeight(entries[index]);
    final viewTop = _scroll.offset;
    final viewBottom = viewTop + _scroll.position.viewportDimension;
    if (top < viewTop) {
      _scroll.jumpTo(top);
    } else if (bottom > viewBottom) {
      _scroll.jumpTo(bottom - _scroll.position.viewportDimension);
    }
  }

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() => _selected = 0));
    // The shell's autofocus Focus node would otherwise keep keyboard focus;
    // claim it for the search field so typing works immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<_PaletteEntry> _entries(BuildContext context) {
    final varta = context.read<VartaStore>();
    final ws = context.read<WorkspaceStore>();
    final settings = context.read<SettingsStore>();

    void close() => varta.toggleCommandPalette(false);

    final entries = <_PaletteEntry>[
      // Live theme preview actions, pinned to the top while previewing.
      if (ws.previewedTheme != null &&
          ws.previewedTheme!.id != ws.activeThemeId) ...[
        _PaletteEntry(
          title: 'Apply theme: ${ws.previewedTheme!.name}',
          subtitle: 'Keep the previewed theme',
          icon: CupertinoIcons.checkmark_circle,
          run: () {
            close();
            final preview = ws.previewedTheme!;
            final isPendingInstall = ws.pendingTheme != null ||
                ws.pendingThemeId != null ||
                !ws.themes.any((t) => t.id == preview.id);
            if (isPendingInstall) {
              ws.confirmInstallTheme();
            } else {
              ws.setActiveThemeId(preview.id);
            }
          },
        ),
        _PaletteEntry(
          title: 'Revert theme preview',
          subtitle: 'Back to ${ws.activeTheme?.name ?? 'previous theme'}',
          icon: CupertinoIcons.xmark_circle,
          run: () {
            close();
            ws.revertThemePreview();
          },
        ),
      ],
      _PaletteEntry(
        title: 'New HTTP request',
        icon: CupertinoIcons.globe,
        run: () {
          close();
          varta.newTab(RequestProtocol.rest);
        },
      ),
      _PaletteEntry(
        title: 'New WebSocket',
        icon: CupertinoIcons.bolt_horizontal,
        run: () {
          close();
          varta.newTab(RequestProtocol.ws);
        },
      ),
      _PaletteEntry(
        title: 'New GraphQL request',
        icon: CupertinoIcons.hexagon,
        run: () {
          close();
          varta.newTab(RequestProtocol.graphql);
        },
      ),
      _PaletteEntry(
        title: 'New gRPC call',
        icon: CupertinoIcons.arrow_left_right,
        run: () {
          close();
          varta.newTab(RequestProtocol.grpc);
        },
      ),
      _PaletteEntry(
        title: 'Send active request',
        icon: CupertinoIcons.paperplane,
        run: () {
          close();
          varta.sendActiveRequest();
        },
      ),
      _PaletteEntry(
        title: 'Save active request',
        icon: CupertinoIcons.square_arrow_down,
        run: () {
          close();
          varta.saveActiveRequest();
        },
      ),
      _PaletteEntry(
        title: 'Toggle history',
        icon: CupertinoIcons.clock,
        run: () {
          close();
          varta.toggleHistory();
        },
      ),
      _PaletteEntry(
        title: 'Manage environments',
        icon: CupertinoIcons.layers_alt,
        run: () {
          close();
          varta.openEnvEditor();
        },
      ),
      _PaletteEntry(
        title: 'Import collection',
        icon: CupertinoIcons.square_arrow_down_on_square,
        run: () {
          close();
          varta.openImportModal();
        },
      ),
      _PaletteEntry(
        title: 'Export active collection',
        icon: CupertinoIcons.square_arrow_up,
        run: () {
          close();
          final id = ws.activeCollectionId;
          varta.openExportModal(
            id == null
                ? null
                : ExportModalTarget(
                    kind: ExportTargetKind.collection, id: id),
          );
        },
      ),
      _PaletteEntry(
        title: 'Export entire workspace',
        icon: CupertinoIcons.square_arrow_up_on_square,
        run: () {
          close();
          varta.openExportModal(
            const ExportModalTarget(kind: ExportTargetKind.workspace),
          );
        },
      ),
      _PaletteEntry(
        title: 'Theme picker',
        icon: CupertinoIcons.paintbrush,
        run: () {
          close();
          varta.openThemePicker();
        },
      ),
      _PaletteEntry(
        title: 'Settings',
        icon: CupertinoIcons.gear,
        run: () {
          close();
          settings.openSettings();
        },
      ),
    ];

    // Every request across the workspace's collections
    for (final tree in ws.allWorkspaceTrees) {
      for (final req in collectAllRequests(tree)) {
        entries.add(_PaletteEntry(
          title: requestName(req),
          subtitle:
              '${tree.collection.name} · ${requestBadgeLabel(req)}',
          icon: CupertinoIcons.doc_text,
          run: () {
            close();
            varta.openRequest(req);
          },
        ));
      }
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();
    final query = _search.text.trim().toLowerCase();
    final all = _entries(context);
    final filtered = query.isEmpty
        ? all
        : all
            .where((e) =>
                e.title.toLowerCase().contains(query) ||
                (e.subtitle?.toLowerCase().contains(query) ?? false))
            .toList();
    final selected = _selected.clamp(0, filtered.isEmpty ? 0 : filtered.length - 1);

    void close() => varta.toggleCommandPalette(false);

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: close,
            child: Container(color: const Color(0xB3000000)),
          ),
        ),
        Positioned(
          top: 90,
          left: 0,
          right: 0,
          child: Center(
            child: Container(
              width: 560,
              constraints: const BoxConstraints(maxHeight: 420),
              decoration: BoxDecoration(
                color: t.panel,
                borderRadius: BorderRadius.circular(t.radiusLg),
                border: Border.all(color: t.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x99000000),
                    blurRadius: 40,
                    offset: Offset(0, 16),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(CupertinoIcons.search,
                            size: 15, color: t.textMuted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Focus(
                            // Arrow keys navigate the result list instead of
                            // moving the text cursor.
                            onKeyEvent: (node, event) {
                              if (event is! KeyDownEvent) {
                                return KeyEventResult.ignored;
                              }
                              if (event.logicalKey ==
                                  LogicalKeyboardKey.arrowDown) {
                                final next = (selected + 1).clamp(0,
                                    filtered.isEmpty ? 0 : filtered.length - 1);
                                setState(() => _selected = next);
                                _scrollToSelected(next, filtered);
                                return KeyEventResult.handled;
                              }
                              if (event.logicalKey ==
                                  LogicalKeyboardKey.arrowUp) {
                                final next = (selected - 1).clamp(0,
                                    filtered.isEmpty ? 0 : filtered.length - 1);
                                setState(() => _selected = next);
                                _scrollToSelected(next, filtered);
                                return KeyEventResult.handled;
                              }
                              return KeyEventResult.ignored;
                            },
                            child: EditableText(
                              controller: _search,
                              focusNode: _focus,
                              autofocus: true,
                              style: TextStyle(
                                color: t.textPrimary,
                                fontSize: 14,
                              ),
                              cursorColor: t.primary,
                              backgroundCursorColor: t.textMuted,
                              selectionColor: t.primary.withAlpha(70),
                              maxLines: 1,
                              onSubmitted: (_) {
                                if (filtered.isNotEmpty) {
                                  filtered[selected].run();
                                }
                              },
                            ),
                          ),
                        ),
                        if (_search.text.isEmpty)
                          Text(
                            'Type to search actions & requests',
                            style: TextStyle(
                                color: t.textMuted, fontSize: 11.5),
                          ),
                      ],
                    ),
                  ),
                  Container(height: 1, color: t.borderMuted),
                  Flexible(
                    child: filtered.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: StudioPlaceholder(
                              icon: CupertinoIcons.search,
                              title: 'No matches',
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            shrinkWrap: true,
                            padding: const EdgeInsets.all(6),
                            itemCount: filtered.length,
                            itemBuilder: (context, i) {
                              final e = filtered[i];
                              final isSel = i == selected;
                              return _PaletteTile(
                                entry: e,
                                selected: isSel,
                                onTap: e.run,
                                onHover: () {
                                  if (_selected != i) {
                                    setState(() => _selected = i);
                                  }
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PaletteTile extends StatefulWidget {
  final _PaletteEntry entry;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onHover;
  const _PaletteTile({
    required this.entry,
    required this.selected,
    required this.onTap,
    this.onHover,
  });

  @override
  State<_PaletteTile> createState() => _PaletteTileState();
}

class _PaletteTileState extends State<_PaletteTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final active = widget.selected || _hover;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hover = true);
        widget.onHover?.call();
      },
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: active ? t.primary.withAlpha(24) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(widget.entry.icon,
                  size: 14,
                  color: active ? t.primary : t.textSecondary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (widget.entry.subtitle != null)
                      Text(
                        widget.entry.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: t.textMuted, fontSize: 10.5),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
