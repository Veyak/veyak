import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/request_helpers.dart';

/// Fresh Studio global history drawer (right side).
class GlobalHistoryDrawer extends StatelessWidget {
  const GlobalHistoryDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final varta = context.watch<VartaStore>();

    return StudioDrawer(
      title: 'History',
      width: 400,
      onClose: () => varta.toggleHistory(false),
      headerActions: [
        if (varta.historyEntries.isNotEmpty)
          StudioIconButton(
            icon: CupertinoIcons.delete,
            tooltip: 'Clear all history',
            onTap: () async {
              final ok = await showStudioConfirm(
                context,
                title: 'Clear history',
                message: 'Remove all history entries?',
              );
              if (ok) await varta.clearHistory();
            },
          ),
      ],
      child: varta.historyEntries.isEmpty
          ? const StudioPlaceholder(
              icon: CupertinoIcons.clock,
              title: 'No history yet',
              subtitle: 'Every response you receive is recorded here.',
            )
          : ListView(
              padding: const EdgeInsets.all(10),
              children: [
                for (final entry in varta.historyEntries)
                  _GlobalHistoryTile(entry: entry),
              ],
            ),
    );
  }
}

class _GlobalHistoryTile extends StatefulWidget {
  final HistoryEntry entry;
  const _GlobalHistoryTile({required this.entry});

  @override
  State<_GlobalHistoryTile> createState() => _GlobalHistoryTileState();
}

class _GlobalHistoryTileState extends State<_GlobalHistoryTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();
    final entry = widget.entry;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () {
          varta.toggleHistory(false);
          varta.openHistoryEntry(entry);
        },
        child: Container(
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : t.bg,
            borderRadius: BorderRadius.circular(t.radiusMd),
            border: Border.all(color: t.borderMuted),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  MethodBadge(label: httpMethodLabel(entry.method)),
                  const SizedBox(width: 8),
                  Text(
                    '${entry.status}',
                    style: TextStyle(
                      color: t.statusColor(entry.status),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatDuration(entry.durationMs.toInt()),
                    style:
                        TextStyle(color: t.textSecondary, fontSize: 11),
                  ),
                  const Spacer(),
                  Text(
                    formatTimestampHms(entry.createdAt),
                    style: TextStyle(color: t.textMuted, fontSize: 10.5),
                  ),
                  if (_hover) ...[
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () async {
                        // Deleting a history entry is permanent — confirm.
                        final ok = await showStudioConfirm(
                          context,
                          title: 'Delete history entry?',
                          message:
                              'This removes the entry permanently.',
                          confirmLabel: 'Delete',
                          destructive: true,
                        );
                        if (ok) varta.deleteHistoryEntry(entry.id);
                      },
                      child: Icon(CupertinoIcons.trash,
                          size: 12, color: t.error),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 5),
              Text(
                entry.name?.isNotEmpty == true ? entry.name! : entry.url,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (entry.name?.isNotEmpty == true)
                Text(
                  entry.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.monoStyle
                      .copyWith(fontSize: 10.5, color: t.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
