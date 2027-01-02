import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/settings_store.dart';
import '../state/varta_store.dart';
import '../state/workflow_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';
import 'workflow_editor.dart' show runWorkflowWithInputs;

/// Studio sidebar — the request/folder tree of the active collection.
/// Workspace, collection and environment switching lives in the titlebar.
class StudioSidebar extends StatefulWidget {
  const StudioSidebar({super.key});

  @override
  State<StudioSidebar> createState() => _StudioSidebarState();
}

class _StudioSidebarState extends State<StudioSidebar> {
  final Set<String> _expandedFolders = {};

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final settings = context.watch<SettingsStore>();
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final workflows = context.watch<WorkflowStore>();
    final tree = ws.activeCollectionTree;

    if (!settings.isSidebarOpen) return const SizedBox.shrink();

    if (workflows.sidebarMode == SidebarMode.workflows) {
      // Deferred: ensureLoaded can synchronously notify on the error path,
      // which is illegal during build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        workflows.ensureLoaded(ws.activeWorkspaceId);
      });
    }

    return Row(
      children: [
        Container(
          width: settings.sidebarWidth,
          decoration: BoxDecoration(
            color: t.panel,
            border: Border(right: BorderSide(color: t.borderMuted)),
          ),
          clipBehavior: Clip.hardEdge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mode toggle
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: StudioSegmented<SidebarMode>(
                  options: const [
                    (SidebarMode.requests, 'Requests'),
                    (SidebarMode.workflows, 'Workflows'),
                  ],
                  selected: workflows.sidebarMode,
                  onSelect: workflows.setSidebarMode,
                ),
              ),
              // Header
              if (workflows.sidebarMode == SidebarMode.requests)
                _buildRequestsHeader(context, t, ws, varta)
              else
                _buildWorkflowsHeader(context, t, ws, workflows),
              Container(height: 1, color: t.borderMuted),
              // Tree / workflow list
              Expanded(
                child: workflows.sidebarMode == SidebarMode.workflows
                    ? _buildWorkflowList(context, t, ws, workflows)
                    : _buildRequestTree(context, t, tree),
              ),
            ],
          ),
        ),
        // Resize handle
        MouseRegion(
          cursor: SystemMouseCursors.resizeLeftRight,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragUpdate: (d) => context
                .read<SettingsStore>()
                .setSidebarWidth(settings.sidebarWidth + d.delta.dx),
            child: Container(width: 5, color: const Color(0x00000000)),
          ),
        ),
      ],
    );
  }
  Widget _buildRequestsHeader(
    BuildContext context,
    StudioTheme t,
    WorkspaceStore ws,
    VartaStore varta,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Text('REQUESTS', style: t.sectionLabelStyle),
          ),
          Builder(
            builder: (ctx) => StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'New…',
              onTap: () => showStudioMenu(ctx, [
                StudioMenuItem(
                  label: 'New request',
                  icon: CupertinoIcons.plus,
                  iconColor: t.success,
                  onTap: () async {
                    final collectionId = ws.activeCollectionId;
                    if (collectionId == null) {
                      ws.showError(
                          'Select a collection first — requests live inside collections.');
                      return;
                    }
                    final created = await ws.createRequest(
                        collectionId, null, 'Untitled request', 'http');
                    if (created != null) varta.openRequest(created);
                  },
                ),
                StudioMenuItem(
                  label: 'New folder',
                  icon: CupertinoIcons.folder_badge_plus,
                  iconColor: t.success,
                  onTap: () async {
                    final collectionId = ws.activeCollectionId;
                    if (collectionId == null) return;
                    final name = await showStudioPrompt(
                      context,
                      title: 'New folder',
                      hint: 'Folder name',
                      confirmLabel: 'Create',
                    );
                    if (name != null && name.trim().isNotEmpty) {
                      await ws.createFolder(collectionId, null, name.trim());
                    }
                  },
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWorkflowsHeader(
    BuildContext context,
    StudioTheme t,
    WorkspaceStore ws,
    WorkflowStore workflows,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Text('WORKFLOWS', style: t.sectionLabelStyle),
          ),
          StudioIconButton(
            icon: CupertinoIcons.add,
            tooltip: 'New workflow',
            onTap: () async {
              final workspaceId = ws.activeWorkspaceId;
              if (workspaceId == null) return;
              final name = await showStudioPrompt(
                context,
                title: 'New workflow',
                hint: 'e.g. Provision volume for user',
                confirmLabel: 'Create',
              );
              if (name != null && name.trim().isNotEmpty) {
                await workflows.create(workspaceId, name.trim());
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRequestTree(
    BuildContext context,
    StudioTheme t,
    CollectionTree? tree,
  ) {
    if (tree == null) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.folder,
        title: 'No collection selected',
        subtitle: 'Pick a collection from the top bar to browse its requests.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        for (final node in tree.folders)
          _FolderTile(
            node: node,
            depth: 0,
            expandedFolders: _expandedFolders,
            onToggleFolder: (id) => setState(() {
              if (!_expandedFolders.remove(id)) {
                _expandedFolders.add(id);
              }
            }),
          ),
        for (final req in tree.requests) _RequestTile(request: req, depth: 0),
        if (tree.folders.isNotEmpty || tree.requests.isNotEmpty)
          const _RootDropZone(),
        if (tree.folders.isEmpty && tree.requests.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: StudioPlaceholder(
              icon: CupertinoIcons.doc_text,
              title: 'Empty collection',
              subtitle: 'Create a request to get started.',
            ),
          ),
      ],
    );
  }

  Widget _buildWorkflowList(
    BuildContext context,
    StudioTheme t,
    WorkspaceStore ws,
    WorkflowStore workflows,
  ) {
    if (workflows.workflows.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.arrow_right_arrow_left,
        title: 'No workflows yet',
        subtitle:
            'Chain requests together: login → create pool → create volume → assign.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        for (final w in workflows.workflows)
          _WorkflowTile(workflow: w, workspaceStore: ws),
      ],
    );
  }

}

/// Payload carried while dragging a request or folder in the tree.
class _DragItem {
  final String id;
  final String type; // 'request' | 'folder'
  const _DragItem(this.id, this.type);
}

int _sortOrderOf(RequestItem item) => switch (item) {
      RequestItem_Http(:final field0) => field0.sortOrder.toInt(),
      RequestItem_Grpc(:final field0) => field0.sortOrder.toInt(),
      RequestItem_GraphQL(:final field0) => field0.sortOrder.toInt(),
    };

class _DragFeedback extends StatelessWidget {
  final String label;
  final String badge;
  const _DragFeedback({required this.label, required this.badge});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: t.panelRaised,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: t.primary),
        boxShadow: const [
          BoxShadow(color: Color(0x88000000), blurRadius: 14),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MethodBadge(label: badge),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              color: t.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    );
  }

}

/// A workflow row in the sidebar's Workflows mode.
class _WorkflowTile extends StatefulWidget {
  final Workflow workflow;
  final WorkspaceStore workspaceStore;
  const _WorkflowTile({required this.workflow, required this.workspaceStore});

  @override
  State<_WorkflowTile> createState() => _WorkflowTileState();
}

class _WorkflowTileState extends State<_WorkflowTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final workflows = context.watch<WorkflowStore>();
    final w = widget.workflow;
    final isActive = workflows.active?.id == w.id;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => workflows.open(w.workspaceId, w.id),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.only(left: 8, top: 5, bottom: 5, right: 4),
          decoration: BoxDecoration(
            color: isActive
                ? t.primary.withAlpha(26)
                : _hover
                    ? t.panelRaised
                    : null,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Icon(
                CupertinoIcons.arrow_right_arrow_left,
                size: 13,
                color: isActive ? t.primary : t.textMuted,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  w.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isActive ? t.textPrimary : t.textSecondary,
                    fontSize: 12,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (_hover)
                Builder(
                  builder: (ctx) => StudioIconButton(
                    icon: CupertinoIcons.ellipsis,
                    size: 22,
                    onTap: () => showStudioMenu(ctx, [
                      StudioMenuItem(
                        label: 'Open',
                        icon: CupertinoIcons.arrow_up_right_square,
                        onTap: () => workflows.open(w.workspaceId, w.id),
                      ),
                      StudioMenuItem(
                        label: 'Run',
                        icon: CupertinoIcons.play_fill,
                        iconColor: t.success,
                        onTap: () async {
                          await workflows.open(w.workspaceId, w.id);
                          if (!context.mounted) return;
                          final wf = workflows.active;
                          if (wf != null) {
                            await runWorkflowWithInputs(context, workflows, wf);
                          }
                        },
                      ),
                      const StudioMenuItem.divider(),
                      StudioMenuItem(
                        label: 'Rename',
                        icon: CupertinoIcons.pencil,
                        iconColor: t.secondary,
                        onTap: () async {
                          final name = await showStudioPrompt(
                            context,
                            title: 'Rename workflow',
                            initial: w.name,
                          );
                          if (name != null && name.trim().isNotEmpty) {
                            await workflows.save(Workflow(
                              id: w.id,
                              workspaceId: w.workspaceId,
                              name: name.trim(),
                              description: w.description,
                              steps: w.steps,
                              layout: w.layout,
                              strictVariables: w.strictVariables,
                              timeoutSecs: w.timeoutSecs,
                              importScriptVars: w.importScriptVars,
                              failOnScriptTestFailure: w.failOnScriptTestFailure,
                              inputs: w.inputs,
                              teardown: w.teardown,
                              createdAt: w.createdAt,
                              updatedAt: w.updatedAt,
                            ));
                          }
                        },
                      ),
                      StudioMenuItem(
                        label: 'Delete',
                        icon: CupertinoIcons.trash,
                        destructive: true,
                        onTap: () async {
                          final ok = await showStudioConfirm(
                            context,
                            title: 'Delete workflow',
                            message: 'Delete "${w.name}"?',
                          );
                          if (ok) {
                            await workflows.delete(w.workspaceId, w.id);
                          }
                        },
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DropIndicator extends StatelessWidget {
  final Color color;
  const _DropIndicator({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 2,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// Drop zone at the bottom of the tree — drop an item here to move it to
/// the collection root.
class _RootDropZone extends StatefulWidget {
  const _RootDropZone();

  @override
  State<_RootDropZone> createState() => _RootDropZoneState();
}

class _RootDropZoneState extends State<_RootDropZone> {
  bool _active = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.read<WorkspaceStore>();
    return DragTarget<_DragItem>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (_) {
        if (!_active) setState(() => _active = true);
      },
      onLeave: (_) => setState(() => _active = false),
      onAcceptWithDetails: (d) {
        setState(() => _active = false);
        ws.moveItem(
          itemId: d.data.id,
          itemType: d.data.type,
          targetFolderId: null,
          newSortOrder: 0,
        );
      },
      builder: (context, candidates, _) {
        // The zone is only visible while a drag hovers it — a permanent
        // "drop here" strip is noise for a drag-only affordance.
        final hovering = candidates.isNotEmpty || _active;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: hovering ? 30 : 0,
          margin: EdgeInsets.only(top: hovering ? 4 : 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: _active ? t.primary : t.borderMuted,
            ),
            color: _active ? t.primary.withAlpha(16) : null,
          ),
          child: hovering
              ? Center(
                  child: Text(
                    'Drop here to move to root',
                    style: TextStyle(
                      color: _active ? t.primary : t.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}

class _FolderTile extends StatelessWidget {
  final FolderNode node;
  final int depth;
  final Set<String> expandedFolders;
  final ValueChanged<String> onToggleFolder;

  const _FolderTile({
    required this.node,
    required this.depth,
    required this.expandedFolders,
    required this.onToggleFolder,
  });

  @override
  Widget build(BuildContext context) {
    final expanded = expandedFolders.contains(node.folder.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FolderRow(
          node: node,
          depth: depth,
          expanded: expanded,
          onToggle: () => onToggleFolder(node.folder.id),
        ),
        if (expanded) ...[
          for (final child in node.children)
            _FolderTile(
              node: child,
              depth: depth + 1,
              expandedFolders: expandedFolders,
              onToggleFolder: onToggleFolder,
            ),
          for (final req in node.requests)
            _RequestTile(request: req, depth: depth + 1),
        ],
      ],
    );
  }
}

class _FolderRow extends StatefulWidget {
  final FolderNode node;
  final int depth;
  final bool expanded;
  final VoidCallback onToggle;

  const _FolderRow({
    required this.node,
    required this.depth,
    required this.expanded,
    required this.onToggle,
  });

  @override
  State<_FolderRow> createState() => _FolderRowState();
}

class _FolderRowState extends State<_FolderRow> {
  bool _hover = false;
  bool _dropActive = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.read<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final folder = widget.node.folder;

    return DragTarget<_DragItem>(
      onWillAcceptWithDetails: (d) =>
          d.data.id != folder.id && d.data.id.isNotEmpty,
      onMove: (_) {
        if (!_dropActive) setState(() => _dropActive = true);
      },
      onLeave: (_) {
        if (_dropActive) setState(() => _dropActive = false);
      },
      onAcceptWithDetails: (d) {
        setState(() => _dropActive = false);
        ws.moveItem(
          itemId: d.data.id,
          itemType: d.data.type,
          targetFolderId: folder.id,
          newSortOrder: 0,
        );
      },
      builder: (context, candidates, _) {
        return Draggable<_DragItem>(
          data: _DragItem(folder.id, 'folder'),
          feedback: _DragFeedback(label: folder.name, badge: 'DIR'),
          childWhenDragging:
              Opacity(opacity: 0.35, child: _folderContent(t, ws, varta)),
          child: Container(
            decoration: _dropActive
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: t.primary, width: 1.4),
                    color: t.primary.withAlpha(18),
                  )
                : null,
            child: _folderContent(t, ws, varta),
          ),
        );
      },
    );
  }

  Widget _folderContent(StudioTheme t, WorkspaceStore ws, VartaStore varta) {
    final folder = widget.node.folder;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onToggle,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.only(
            left: 8.0 + widget.depth * 14,
            top: 5,
            bottom: 5,
            right: 4,
          ),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : null,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              Icon(
                widget.expanded
                    ? CupertinoIcons.chevron_down
                    : CupertinoIcons.chevron_right,
                size: 10,
                color: t.textMuted,
              ),
              const SizedBox(width: 5),
              Icon(CupertinoIcons.folder, size: 13, color: t.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  folder.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_hover)
                Builder(
                  builder: (ctx) => StudioIconButton(
                    icon: CupertinoIcons.ellipsis,
                    size: 22,
                    onTap: () => showStudioMenu(ctx, [
                      StudioMenuItem(
                        label: 'New request',
                        icon: CupertinoIcons.plus,
                        iconColor: t.success,
                        onTap: () async {
                          final created = await ws.createRequest(
                              folder.collectionId,
                              folder.id,
                              'Untitled request',
                              'http');
                          if (created != null) varta.openRequest(created);
                        },
                      ),
                      StudioMenuItem(
                        label: 'New subfolder',
                        icon: CupertinoIcons.folder_badge_plus,
                        iconColor: t.success,
                        onTap: () async {
                          final name = await showStudioPrompt(
                            context,
                            title: 'New subfolder',
                            hint: 'Folder name',
                            confirmLabel: 'Create',
                          );
                          if (name != null && name.trim().isNotEmpty) {
                            await ws.createFolder(folder.collectionId,
                                folder.id, name.trim());
                          }
                        },
                      ),
                      const StudioMenuItem.divider(),
                      StudioMenuItem(
                        label: 'Rename',
                        icon: CupertinoIcons.pencil,
                        iconColor: t.secondary,
                        onTap: () async {
                          final name = await showStudioPrompt(
                            context,
                            title: 'Rename folder',
                            initial: folder.name,
                          );
                          if (name != null && name.trim().isNotEmpty) {
                            await ws.renameFolder(folder.collectionId,
                                folder.id, name.trim());
                          }
                        },
                      ),
                      StudioMenuItem(
                        label: 'Delete',
                        icon: CupertinoIcons.trash,
                        destructive: true,
                        onTap: () async {
                          final ok = await showStudioConfirm(
                            context,
                            title: 'Delete folder',
                            message:
                                'Delete "${folder.name}" and everything inside it?',
                          );
                          if (ok) await ws.deleteFolder(folder.id);
                        },
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestTile extends StatefulWidget {
  final RequestItem request;
  final int depth;
  const _RequestTile({required this.request, required this.depth});

  @override
  State<_RequestTile> createState() => _RequestTileState();
}

class _RequestTileState extends State<_RequestTile> {
  bool _hover = false;
  bool _dropAfter = false;
  bool _dropActive = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final ws = context.read<WorkspaceStore>();
    final req = widget.request;
    final reqId = requestId(req);
    final isActive = varta.activeTabId == reqId;

    return DragTarget<_DragItem>(
      onWillAcceptWithDetails: (d) => d.data.id != reqId,
      onMove: (d) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null) return;
        final local = box.globalToLocal(d.offset);
        final after = local.dy > box.size.height / 2;
        if (after != _dropAfter || !_dropActive) {
          setState(() {
            _dropAfter = after;
            _dropActive = true;
          });
        }
      },
      onLeave: (_) => setState(() => _dropActive = false),
      onAcceptWithDetails: (d) {
        setState(() => _dropActive = false);
        ws.moveItem(
          itemId: d.data.id,
          itemType: d.data.type,
          targetFolderId: requestFolderId(req),
          newSortOrder: _sortOrderOf(req) + (_dropAfter ? 1 : -1),
        );
      },
      builder: (context, candidates, _) {
        final tile = _buildTile(t, varta, ws, req, reqId, isActive);
        return Draggable<_DragItem>(
          data: _DragItem(reqId, 'request'),
          feedback: _DragFeedback(
            label: requestName(req),
            badge: requestBadgeLabel(req),
          ),
          childWhenDragging: Opacity(opacity: 0.35, child: tile),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_dropActive && !_dropAfter)
                _DropIndicator(color: t.primary),
              tile,
              if (_dropActive && _dropAfter) _DropIndicator(color: t.primary),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTile(
    StudioTheme t,
    VartaStore varta,
    WorkspaceStore ws,
    RequestItem req,
    String reqId,
    bool isActive,
  ) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => varta.openRequest(req),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: EdgeInsets.only(
            left: 8.0 + widget.depth * 14,
            top: 5,
            bottom: 5,
            right: 4,
          ),
          decoration: BoxDecoration(
            color: isActive
                ? t.primary.withAlpha(26)
                : _hover
                    ? t.panelRaised
                    : null,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Row(
            children: [
              MethodBadge(label: requestBadgeLabel(req)),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  requestName(req),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isActive ? t.textPrimary : t.textSecondary,
                    fontSize: 12,
                    fontWeight:
                        isActive ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (_hover)
                Builder(
                  builder: (ctx) => StudioIconButton(
                    icon: CupertinoIcons.ellipsis,
                    size: 22,
                    onTap: () => showStudioMenu(ctx, [
                      StudioMenuItem(
                        label: 'Open',
                        icon: CupertinoIcons.arrow_up_right_square,
                        onTap: () => varta.openRequest(req),
                      ),
                      StudioMenuItem(
                        label: 'Code snippet',
                        icon: CupertinoIcons
                            .chevron_left_slash_chevron_right,
                        iconColor: t.secondary,
                        onTap: () {
                          varta.openRequest(req);
                          varta.openCodeSnippetModal();
                        },
                      ),
                      const StudioMenuItem.divider(),
                      StudioMenuItem(
                        label: 'Rename',
                        icon: CupertinoIcons.pencil,
                        iconColor: t.secondary,
                        onTap: () async {
                          final name = await showStudioPrompt(
                            context,
                            title: 'Rename request',
                            initial: requestName(req),
                          );
                          if (name != null && name.trim().isNotEmpty) {
                            await ws.renameRequest(reqId, name.trim());
                          }
                        },
                      ),
                      StudioMenuItem(
                        label: 'Duplicate',
                        icon: CupertinoIcons.doc_on_doc,
                        iconColor: t.success,
                        onTap: () => ws.duplicateRequest(reqId),
                      ),
                      StudioMenuItem(
                        label: 'Delete',
                        icon: CupertinoIcons.trash,
                        destructive: true,
                        onTap: () async {
                          final ok = await showStudioConfirm(
                            context,
                            title: 'Delete request',
                            message: 'Delete "${requestName(req)}"?',
                          );
                          if (ok) await ws.deleteRequest(reqId);
                        },
                      ),
                    ]),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
