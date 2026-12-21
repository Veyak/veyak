import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Shared dropdown shell used by the titlebar pickers: click → popup menu.
class _DropdownShell extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color? accent;
  final List<StudioMenuItem> Function() items;
  final double menuWidth;

  const _DropdownShell({
    required this.icon,
    required this.label,
    required this.items,
    this.accent,
    this.menuWidth = 220,
  });

  @override
  State<_DropdownShell> createState() => _DropdownShellState();
}

class _DropdownShellState extends State<_DropdownShell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => showStudioMenu(context, widget.items(),
            width: widget.menuWidth),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : const Color(0x00000000),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _hover ? t.border : t.borderMuted,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon,
                  size: 11, color: widget.accent ?? t.textMuted),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(CupertinoIcons.chevron_down,
                  size: 8, color: t.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Workspace switcher dropdown for the titlebar.
class WorkspaceDropdown extends StatelessWidget {
  const WorkspaceDropdown({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final active = ws.workspaces
        .where((w) => w.id == ws.activeWorkspaceId)
        .firstOrNull;

    return _DropdownShell(
      icon: CupertinoIcons.square_grid_2x2,
      label: active?.name ?? 'Workspace',
      items: () => [
        for (final w in ws.workspaces)
          StudioMenuItem(
            label: w.name,
            icon: w.id == ws.activeWorkspaceId
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.square_grid_2x2,
            iconColor: w.id == ws.activeWorkspaceId ? t.primary : null,
            onTap: () => ws.setActiveWorkspace(w.id),
          ),
        const StudioMenuItem.divider(),
        StudioMenuItem(
          label: 'New workspace',
          icon: CupertinoIcons.add,
          iconColor: t.success,
          onTap: () async {
            final name = await showStudioPrompt(
              context,
              title: 'New workspace',
              hint: 'Workspace name',
              confirmLabel: 'Create',
            );
            if (name != null && name.trim().isNotEmpty) {
              await ws.createWorkspace(name.trim());
            }
          },
        ),
        if (active != null)
          StudioMenuItem(
            label: 'Rename workspace',
            icon: CupertinoIcons.pencil,
            iconColor: t.secondary,
            onTap: () async {
              final name = await showStudioPrompt(
                context,
                title: 'Rename workspace',
                initial: active.name,
              );
              if (name != null && name.trim().isNotEmpty) {
                await ws.renameWorkspace(active.id, name.trim());
              }
            },
          ),
      ],
    );
  }
}

/// Collection switcher + request browser dropdown for the titlebar.
/// Replaces the old sidebar: switch collections, manage the active one,
/// and open any request in it.
class CollectionDropdown extends StatelessWidget {
  const CollectionDropdown({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final active = ws.collections
        .where((c) => c.id == ws.activeCollectionId)
        .firstOrNull;
    final tree = ws.activeCollectionTree;

    return _DropdownShell(
      icon: CupertinoIcons.folder,
      label: active?.name ?? 'No collection',
      menuWidth: 280,
      items: () => [
        // Switch collection
        for (final c in ws.collections)
          StudioMenuItem(
            label: c.name,
            icon: c.id == ws.activeCollectionId
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.folder,
            iconColor: c.id == ws.activeCollectionId ? t.primary : null,
            onTap: () => ws.setActiveCollection(c.id),
          ),
        const StudioMenuItem.divider(),
        // Manage
        StudioMenuItem(
          label: 'New collection',
          icon: CupertinoIcons.folder_badge_plus,
          iconColor: t.success,
          onTap: () async {
            final name = await showStudioPrompt(
              context,
              title: 'New collection',
              hint: 'Collection name',
              confirmLabel: 'Create',
            );
            if (name != null && name.trim().isNotEmpty) {
              await ws.createCollection(name.trim());
            }
          },
        ),
        if (active != null) ...[
          StudioMenuItem(
            label: 'New request',
            icon: CupertinoIcons.plus,
            iconColor: t.success,
            onTap: () async {
              final created = await ws.createRequest(
                  active.id, null, 'Untitled request', 'http');
              if (created != null) varta.openRequest(created);
            },
          ),
          StudioMenuItem(
            label: 'New folder',
            icon: CupertinoIcons.folder_badge_plus,
            iconColor: t.success,
            onTap: () async {
              final name = await showStudioPrompt(
                context,
                title: 'New folder',
                hint: 'Folder name',
                confirmLabel: 'Create',
              );
              if (name != null && name.trim().isNotEmpty) {
                await ws.createFolder(active.id, null, name.trim());
              }
            },
          ),
          StudioMenuItem(
            label: 'Rename collection',
            icon: CupertinoIcons.pencil,
            iconColor: t.secondary,
            onTap: () async {
              final name = await showStudioPrompt(
                context,
                title: 'Rename collection',
                initial: active.name,
              );
              if (name != null && name.trim().isNotEmpty) {
                await ws.renameCollection(active.id, name.trim());
              }
            },
          ),
          StudioMenuItem(
            label: 'Import…',
            icon: CupertinoIcons.square_arrow_down,
            iconColor: t.secondary,
            onTap: () => varta.openImportModal(active.id),
          ),
          StudioMenuItem(
            label: 'Export…',
            icon: CupertinoIcons.square_arrow_up,
            iconColor: t.secondary,
            onTap: () => varta.openExportModal(
              ExportModalTarget(
                  kind: ExportTargetKind.collection, id: active.id),
            ),
          ),
          StudioMenuItem(
            label: 'Delete collection',
            icon: CupertinoIcons.trash,
            destructive: true,
            onTap: () async {
              final ok = await showStudioConfirm(
                context,
                title: 'Delete collection',
                message: 'Delete "${active.name}" and all its requests?',
              );
              if (ok) await ws.deleteCollection(active.id);
            },
          ),
        ],
        // Requests in the active collection
        if (tree != null) ...[
          const StudioMenuItem.divider(),
          ..._requestItems(context, tree, varta),
        ],
      ],
    );
  }

  List<StudioMenuItem> _requestItems(
    BuildContext context,
    CollectionTree tree,
    VartaStore varta,
  ) {
    final items = <StudioMenuItem>[];

    void addRequest(RequestItem req, String? folderPath) {
      final label = folderPath == null
          ? requestName(req)
          : '$folderPath / ${requestName(req)}';
      items.add(StudioMenuItem(
        label: '${requestBadgeLabel(req)}  $label',
        icon: CupertinoIcons.doc_text,
        onTap: () => varta.openRequest(req),
      ));
    }

    void walk(List<FolderNode> nodes, String path) {
      for (final node in nodes) {
        final p = path.isEmpty ? node.folder.name : '$path / ${node.folder.name}';
        for (final req in node.requests) {
          addRequest(req, p);
        }
        walk(node.children, p);
      }
    }

    for (final req in tree.requests) {
      addRequest(req, null);
    }
    walk(tree.folders, '');
    return items;
  }
}

/// Environment switcher dropdown for the titlebar.
class EnvironmentDropdown extends StatelessWidget {
  const EnvironmentDropdown({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final active = ws.activeEnvironment;

    return _DropdownShell(
      icon: CupertinoIcons.layers_alt,
      label: active?.environment.name ?? 'No env',
      accent: active != null ? t.secondary : null,
      items: () => [
        StudioMenuItem(
          label: 'No environment',
          icon: ws.activeEnvironmentId == null
              ? CupertinoIcons.checkmark_circle_fill
              : CupertinoIcons.circle,
          iconColor: ws.activeEnvironmentId == null ? t.secondary : null,
          onTap: () => ws.setActiveEnvironment(null),
        ),
        for (final env in ws.environments)
          StudioMenuItem(
            label: env.environment.name,
            icon: ws.activeEnvironmentId == env.environment.id
                ? CupertinoIcons.checkmark_circle_fill
                : CupertinoIcons.circle,
            iconColor:
                ws.activeEnvironmentId == env.environment.id
                    ? t.secondary
                    : null,
            onTap: () => ws.setActiveEnvironment(env.environment.id),
          ),
        const StudioMenuItem.divider(),
        StudioMenuItem(
          label: 'Manage environments',
          icon: CupertinoIcons.slider_horizontal_3,
          iconColor: t.secondary,
          onTap: () => varta.openEnvEditor(),
        ),
      ],
    );
  }
}
