import 'package:provider/provider.dart';

import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Fresh Studio tab strip — compact pills with method tint, dirty dot and
/// a "+" menu to open a tab per protocol.
class StudioTabStrip extends StatelessWidget {
  const StudioTabStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(bottom: BorderSide(color: t.borderMuted)),
      ),
      clipBehavior: Clip.hardEdge,
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                for (final tab in varta.tabs)
                  _TabChip(
                    key: ValueKey(tab.id),
                    tab: tab,
                    active: tab.id == varta.activeTabId,
                    onTap: () => varta.setActiveTab(tab.id),
                    onClose: () async {
                      // Guard unsaved work: a dirty tab asks before closing.
                      if (tab.isDirty) {
                        final discard = await showStudioConfirm(
                          context,
                          title: 'Close unsaved request?',
                          message:
                              '"${requestName(tab.request)}" has unsaved changes that will be lost.',
                          confirmLabel: 'Discard changes',
                          destructive: true,
                        );
                        if (!discard) return;
                      }
                      varta.closeTab(tab.id);
                    },
                  ),
              ],
            ),
          ),
          Builder(
            builder: (ctx) => StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'New tab',
              onTap: () => showStudioMenu(ctx, [
                StudioMenuItem(
                  label: 'HTTP request',
                  icon: CupertinoIcons.globe,
                  onTap: () => varta.newTab(RequestProtocol.rest),
                ),
                StudioMenuItem(
                  label: 'WebSocket',
                  icon: CupertinoIcons.bolt_horizontal,
                  onTap: () => varta.newTab(RequestProtocol.ws),
                ),
                StudioMenuItem(
                  label: 'GraphQL',
                  icon: CupertinoIcons.hexagon,
                  onTap: () => varta.newTab(RequestProtocol.graphql),
                ),
                StudioMenuItem(
                  label: 'gRPC',
                  icon: CupertinoIcons.arrow_left_right,
                  onTap: () => varta.newTab(RequestProtocol.grpc),
                ),
              ]),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

class _TabChip extends StatefulWidget {
  final RequestTabState tab;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const _TabChip({
    super.key,
    required this.tab,
    required this.active,
    required this.onTap,
    required this.onClose,
  });

  @override
  State<_TabChip> createState() => _TabChipState();
}

class _TabChipState extends State<_TabChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final tab = widget.tab;
    final badge = requestBadgeLabel(tab.request);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: (d) {
          final varta = context.read<VartaStore>();
          final ws = context.read<WorkspaceStore>();
          final t = context.studio;
          final req = tab.request;
          final reqId = requestId(req);
          final isPersisted = !reqId.startsWith('new-');
          showStudioMenuAt(context, d.globalPosition, [
            StudioMenuItem(
              label: 'Code snippet',
              icon: CupertinoIcons.chevron_left_slash_chevron_right,
              iconColor: t.secondary,
              onTap: () {
                varta.setActiveTab(tab.id);
                varta.openCodeSnippetModal();
              },
            ),
            if (isPersisted) ...[
              StudioMenuItem(
                label: 'Rename request',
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
                label: 'Duplicate request',
                icon: CupertinoIcons.doc_on_doc,
                iconColor: t.success,
                onTap: () => ws.duplicateRequest(reqId),
              ),
              StudioMenuItem(
                label: 'Delete request',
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
            ],
            const StudioMenuItem.divider(),
            StudioMenuItem(
              label: 'Close tab',
              icon: CupertinoIcons.xmark,
              onTap: widget.onClose,
            ),
          ]);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          margin: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
          padding: const EdgeInsets.only(left: 9, right: 4),
          decoration: BoxDecoration(
            color: widget.active
                ? t.panelRaised
                : _hover
                    ? t.panelRaised.withAlpha(140)
                    : const Color(0x00000000),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.active ? t.border : const Color(0x00000000),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MethodBadge(label: badge),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(
                  requestName(tab.request),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.active ? t.textPrimary : t.textSecondary,
                    fontSize: 11.5,
                    fontWeight:
                        widget.active ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (tab.isDirty)
                Padding(
                  padding: const EdgeInsets.only(left: 5),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: t.warning,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: widget.onClose,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    CupertinoIcons.xmark,
                    size: 10,
                    color: _hover || widget.active
                        ? t.textMuted
                        : const Color(0x00000000),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
