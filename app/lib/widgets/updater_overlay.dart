import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/update_store.dart';
import '../ui/studio_ui.dart';

/// Fresh Studio updater overlay — release notes, download progress and the
/// manual-install handoff for the downloaded artifact.
class UpdaterOverlay extends StatelessWidget {
  const UpdaterOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final update = context.watch<UpdateStore>();

    return StudioModal(
      title: update.downloaded
          ? 'Update ready'
          : update.isUpdating
              ? 'Downloading update…'
              : 'Update available',
      width: 460,
      onClose: update.dismiss,
      actions: [
        StudioButton(
          label: 'Remind me later',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: update.dismiss,
        ),
        const SizedBox(width: 8),
        if (update.downloaded && update.downloadedPath != null)
          StudioButton(
            label: 'Open releases page',
            kind: StudioButtonKind.primary,
            compact: true,
            onPressed: () => launchUrl(
              Uri.parse(UpdateStore.releasesPage),
              mode: LaunchMode.externalApplication,
            ),
          )
        else if (update.visibleError != null)
          StudioButton(
            label: 'Retry',
            kind: StudioButtonKind.primary,
            compact: true,
            onPressed: update.retry,
          )
        else if (!update.isUpdating)
          StudioButton(
            label: 'Download update',
            kind: StudioButtonKind.primary,
            compact: true,
            onPressed: update.startUpdate,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  gradient: t.brandGradient,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'v${update.releaseVersion}',
                  style: const TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'current v${UpdateStore.currentVersion}',
                style: TextStyle(color: t.textMuted, fontSize: 11.5),
              ),
              if (update.releasedAt.isNotEmpty) ...[
                const Spacer(),
                Text(
                  update.releasedAt,
                  style: TextStyle(color: t.textMuted, fontSize: 11),
                ),
              ],
            ],
          ),
          if (update.changelog.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxHeight: 200),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.borderMuted),
              ),
              child: SingleChildScrollView(
                child: StudioSelectableText(
                  update.changelog,
                  style: TextStyle(
                    color: t.textSecondary,
                    fontSize: 11.5,
                    height: 1.5,
                  ),
                ),
              ),
            ),
          ],
          if (update.isUpdating) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Container(
                height: 6,
                color: t.borderMuted,
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: update.progress.clamp(0.0, 1.0),
                  child: Container(
                    decoration: BoxDecoration(gradient: t.brandGradient),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${(update.progress * 100).toStringAsFixed(0)}%',
              style: TextStyle(color: t.textSecondary, fontSize: 11),
            ),
          ],
          if (update.downloaded && update.downloadedPath != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: t.success.withAlpha(18),
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.success.withAlpha(90)),
              ),
              child: StudioSelectableText(
                'Downloaded to:\n${update.downloadedPath}\n\n'
                'Replace the installed app with this file to finish updating.',
                style: TextStyle(color: t.success, fontSize: 11.5),
              ),
            ),
          ],
          if (update.visibleError != null) ...[
            const SizedBox(height: 12),
            Text(
              update.visibleError!,
              style: TextStyle(color: t.error, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}
