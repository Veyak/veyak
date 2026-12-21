import 'dart:convert';
import 'dart:io';

import 'package:provider/provider.dart';

import '../bridge/models.dart' as m;
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/theme_import.dart';

/// Fresh Studio theme picker — live preview on hover, apply on confirm.
class ThemePickerModal extends StatelessWidget {
  const ThemePickerModal({super.key});

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();

    void close() {
      ws.revertThemePreview();
      varta.closeThemePicker();
    }

    return StudioModal(
      title: 'Themes',
      width: 640,
      height: 480,
      onClose: close,
      actions: [
        StudioButton(
          label: 'Browse registry…',
          icon: CupertinoIcons.cloud_download,
          compact: true,
          onPressed: () => _openRegistry(context),
        ),
      ],
      child: SizedBox(
        height: 380,
        child: ws.themes.isEmpty
            ? const StudioPlaceholder(
                icon: CupertinoIcons.paintbrush,
                title: 'No themes found',
              )
            : GridView.count(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.6,
                children: [
                  for (final theme in ws.themes)
                    _ThemeCard(
                      theme: theme,
                      active: ws.activeThemeId == theme.id,
                      onPreview: () => ws.previewTheme(theme),
                      onApply: () async {
                        await ws.setActiveThemeId(theme.id);
                        varta.closeThemePicker();
                      },
                      onDelete: theme.isBuiltin
                          ? null
                          : () async {
                              final ok = await showStudioConfirm(
                                context,
                                title: 'Delete theme',
                                message: 'Delete "${theme.name}"?',
                              );
                              if (ok) {
                                await ws.deleteCustomTheme(theme.id);
                              }
                            },
                    ),
                ],
              ),
      ),
    );
  }
}

class _ThemeCard extends StatefulWidget {
  final m.Theme theme;
  final bool active;
  final VoidCallback onPreview;
  final VoidCallback onApply;
  final VoidCallback? onDelete;

  const _ThemeCard({
    required this.theme,
    required this.active,
    required this.onPreview,
    required this.onApply,
    this.onDelete,
  });

  @override
  State<_ThemeCard> createState() => _ThemeCardState();
}

class _ThemeCardState extends State<_ThemeCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final theme = widget.theme;
    final preview = StudioTheme.fromModel(theme);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hover = true);
        // Post-frame: hover events can be delivered while the tree is
        // mid-layout after a theme swap; previewing must not notify then.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onPreview();
        });
      },
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onApply,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: preview.panel,
            borderRadius: BorderRadius.circular(t.radiusLg),
            border: Border.all(
              color: widget.active
                  ? t.primary
                  : _hover
                      ? t.border
                      : t.borderMuted,
              width: widget.active ? 1.6 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  // Mini palette swatches
                  for (final c in [
                    preview.primary,
                    preview.secondary,
                    preview.success,
                    preview.warning,
                  ])
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  const Spacer(),
                  if (widget.active)
                    Icon(CupertinoIcons.checkmark_circle_fill,
                        size: 14, color: t.primary),
                  if (_hover && widget.onDelete != null)
                    GestureDetector(
                      onTap: widget.onDelete,
                      child: Icon(CupertinoIcons.trash,
                          size: 13, color: t.error),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                theme.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: preview.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                theme.author.isNotEmpty ? theme.author : theme.variant.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    TextStyle(color: preview.textMuted, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void _openRegistry(BuildContext context) {
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => ThemeRegistryModal(onClose: () => entry.remove()),
  );
  Overlay.of(context).insert(entry);
}

/// Browses the public Veyak theme registry and installs themes from it.
class ThemeRegistryModal extends StatefulWidget {
  final VoidCallback onClose;
  const ThemeRegistryModal({super.key, required this.onClose});

  static const String registryUrl =
      'https://veyak.iamdhakrey.dev/themes/registry.json';

  @override
  State<ThemeRegistryModal> createState() => _ThemeRegistryModalState();
}

class _ThemeRegistryModalState extends State<ThemeRegistryModal> {
  bool _loading = true;
  String? _error;
  List<m.Theme> _themes = const [];

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client
            .getUrl(Uri.parse(ThemeRegistryModal.registryUrl));
        final response = await request.close();
        if (response.statusCode != 200) {
          throw StateError('Registry returned HTTP ${response.statusCode}');
        }
        final body = await response.transform(utf8.decoder).join();
        final list = (jsonDecode(body) as List).cast<dynamic>();
        _themes = [
          for (final entry in list)
            if (entry is Map)
              parseThemeContent(jsonEncode(entry)),
        ];
        _loading = false;
      } finally {
        client.close();
      }
    } catch (e) {
      setState(() {
        _loading = false;
        _error = 'Could not reach the theme registry.\n$e';
      });
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.read<WorkspaceStore>();

    return StudioModal(
      title: 'Theme registry',
      width: 520,
      height: 480,
      onClose: widget.onClose,
      child: SizedBox(
        height: 380,
        child: _loading
            ? const Center(child: StudioSpinner(size: 20))
            : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(CupertinoIcons.exclamationmark_triangle,
                            size: 24, color: t.warning),
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: t.textSecondary, fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        StudioButton(
                          label: 'Retry',
                          compact: true,
                          onPressed: _fetch,
                        ),
                      ],
                    ),
                  )
                : _themes.isEmpty
                    ? const StudioPlaceholder(
                        icon: CupertinoIcons.paintbrush,
                        title: 'No themes published yet',
                      )
                    : ListView(
                        children: [
                          for (final theme in _themes)
                            _RegistryThemeTile(
                              theme: theme,
                              onInstall: () =>
                                  ws.openInstallThemeModal(theme),
                            ),
                        ],
                      ),
      ),
    );
  }
}

class _RegistryThemeTile extends StatelessWidget {
  final m.Theme theme;
  final VoidCallback onInstall;
  const _RegistryThemeTile({required this.theme, required this.onInstall});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final preview = StudioTheme.fromModel(theme);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: preview.panel,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Row(
        children: [
          for (final c in [
            preview.primary,
            preview.secondary,
            preview.success,
          ])
            Container(
              width: 14,
              height: 14,
              margin: const EdgeInsets.only(right: 5),
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  theme.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: preview.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${theme.author.isEmpty ? 'unknown' : theme.author} · '
                  'v${theme.version} · ${theme.variant.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(color: preview.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          StudioButton(
            label: 'Install',
            icon: CupertinoIcons.cloud_download,
            kind: StudioButtonKind.primary,
            compact: true,
            onPressed: onInstall,
          ),
        ],
      ),
    );
  }
}

/// Confirmation modal shown when a `veyak://theme/install` deep link arrives.
class ThemeInstallModal extends StatelessWidget {
  const ThemeInstallModal({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final theme = ws.pendingTheme;

    return StudioModal(
      title: 'Install theme',
      width: 440,
      onClose: () => ws.closeInstallThemeModal(),
      actions: [
        StudioButton(
          label: 'Cancel',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: () => ws.closeInstallThemeModal(),
        ),
        const SizedBox(width: 8),
        StudioButton(
          label: 'Install',
          kind: StudioButtonKind.primary,
          compact: true,
          busy: ws.isInstallingTheme,
          onPressed: theme == null ? null : () => ws.confirmInstallTheme(),
        ),
      ],
      child: theme == null
          ? const Center(child: StudioSpinner(size: 20))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (final c in [
                      parseHexColor(theme.tokens.ui.colorPrimary),
                      parseHexColor(theme.tokens.ui.colorSecondary),
                      parseHexColor(theme.tokens.ui.colorSuccess),
                    ])
                      Container(
                        width: 16,
                        height: 16,
                        margin: const EdgeInsets.only(right: 5),
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  theme.name,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (theme.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    theme.description,
                    style:
                        TextStyle(color: t.textSecondary, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'by ${theme.author.isEmpty ? 'unknown' : theme.author} · v${theme.version}',
                  style: TextStyle(color: t.textMuted, fontSize: 11),
                ),
                if (ws.themeInstallError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    ws.themeInstallError!,
                    style: TextStyle(color: t.error, fontSize: 11.5),
                  ),
                ],
              ],
            ),
    );
  }
}
