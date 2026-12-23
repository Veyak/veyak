import 'dart:convert';
import 'dart:io';

import 'package:provider/provider.dart';

import '../bridge/models.dart' as m;
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/theme_import.dart';

/// Fresh Studio theme picker — live preview on hover, apply on confirm.
class ThemePickerModal extends StatefulWidget {
  const ThemePickerModal({super.key});

  @override
  State<ThemePickerModal> createState() => _ThemePickerModalState();
}

class _ThemePickerModalState extends State<ThemePickerModal> {
  String _query = '';
  m.ThemeVariant? _variant; // null = all variants

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();

    void close() {
      // Don't revert the hover preview here: the titlebar's preview bar
      // (Apply / Revert) is the accept/reject affordance, and it only
      // becomes reachable once this modal is gone. Reverting on close
      // would dismiss it before the user can decide — Revert there is
      // the real cancel.
      varta.closeThemePicker();
    }

    final q = _query.trim().toLowerCase();
    final themes = ws.themes.where((theme) {
      if (_variant != null && theme.variant != _variant) return false;
      if (q.isEmpty) return true;
      return _matches(theme, q);
    }).toList();

    return StudioModal(
      title: 'Themes',
      width: 720,
      height: 560,
      onClose: close,
      actions: [
        StudioButton(
          label: 'Browse registry…',
          icon: CupertinoIcons.cloud_download,
          compact: true,
          onPressed: () => _openRegistry(context),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: StudioField(
                  hint: 'Search themes…',
                  dense: true,
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(width: 10),
              StudioChip(
                label: 'All',
                selected: _variant == null,
                onTap: () => setState(() => _variant = null),
              ),
              const SizedBox(width: 6),
              StudioChip(
                label: 'Dark',
                selected: _variant == m.ThemeVariant.dark,
                onTap: () =>
                    setState(() => _variant = m.ThemeVariant.dark),
              ),
              const SizedBox(width: 6),
              StudioChip(
                label: 'Light',
                selected: _variant == m.ThemeVariant.light,
                onTap: () =>
                    setState(() => _variant = m.ThemeVariant.light),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 420,
            child: themes.isEmpty
                ? const StudioPlaceholder(
                    icon: CupertinoIcons.paintbrush,
                    title: 'No themes found',
                  )
                : GridView.count(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.35,
                    children: [
                      for (final theme in themes)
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
        ],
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
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : t.panel,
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
              Expanded(child: _ThemeThumbnail(preview: preview)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      theme.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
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
              const SizedBox(height: 2),
              Text(
                '${theme.author.isEmpty ? 'unknown' : theme.author} · '
                'v${theme.version} · ${_variantLabel(theme.variant)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.textMuted, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mini app-window mockup rendered in a theme's own colors — a much truer
/// preview of the installed result than bare palette swatches.
class _ThemeThumbnail extends StatelessWidget {
  final StudioTheme preview;
  const _ThemeThumbnail({required this.preview});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: preview.bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: preview.borderMuted),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          // Sidebar strip
          Container(
            width: 24,
            color: preview.panel,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: preview.primary,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 5),
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Container(
                      width: 12,
                      height: 3,
                      color: preview.border,
                    ),
                  ),
              ],
            ),
          ),
          // Main pane: address bar, body lines, primary action
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 20,
                        height: 6,
                        decoration: BoxDecoration(
                          color: preview.methodColor('GET'),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: preview.panelRaised,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 56,
                    height: 5,
                    color: preview.textPrimary.withAlpha(200),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: 38,
                    height: 4,
                    color: preview.textMuted,
                  ),
                  const Spacer(),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      width: 28,
                      height: 9,
                      decoration: BoxDecoration(
                        color: preview.primary,
                        borderRadius: BorderRadius.circular(4.5),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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

  static const String registryUrl = 'https://veyak.app/themes/registry.json';

  @override
  State<ThemeRegistryModal> createState() => _ThemeRegistryModalState();
}

class _ThemeRegistryModalState extends State<ThemeRegistryModal> {
  bool _loading = true;
  String? _error;
  List<m.Theme> _themes = const [];
  String _query = '';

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
    final ws = context.watch<WorkspaceStore>();

    final q = _query.trim().toLowerCase();
    final filtered =
        _themes.where((theme) => q.isEmpty || _matches(theme, q)).toList();

    return StudioModal(
      title: 'Theme registry',
      width: 560,
      height: 520,
      onClose: widget.onClose,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StudioField(
            hint: 'Search registry…',
            dense: true,
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 12),
          SizedBox(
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
                    : filtered.isEmpty
                        ? const StudioPlaceholder(
                            icon: CupertinoIcons.paintbrush,
                            title: 'No themes published yet',
                          )
                        : ListView(
                            children: [
                              for (final theme in filtered)
                                _RegistryThemeTile(
                                  theme: theme,
                                  installed:
                                      _installedTheme(ws.themes, theme.id),
                                  onInstall: () {
                                    // The registry is a raw OverlayEntry and
                                    // paints above the widget-tree modals —
                                    // opening the install modal without
                                    // closing the registry first would leave
                                    // the install popup hidden behind this
                                    // browser.
                                    widget.onClose();
                                    ws.openInstallThemeModal(theme);
                                  },
                                ),
                            ],
                          ),
          ),
        ],
      ),
    );
  }
}

class _RegistryThemeTile extends StatelessWidget {
  final m.Theme theme;

  /// The locally installed copy of this theme, when present.
  final m.Theme? installed;
  final VoidCallback onInstall;

  const _RegistryThemeTile({
    required this.theme,
    required this.installed,
    required this.onInstall,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final preview = StudioTheme.fromModel(theme);
    final hasUpdate = installed != null &&
        _compareVersions(theme.version, installed!.version) > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 108,
            height: 62,
            child: _ThemeThumbnail(preview: preview),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  theme.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (theme.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    theme.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: t.textSecondary, fontSize: 11),
                  ),
                ],
                const SizedBox(height: 3),
                Text(
                  '${theme.author.isEmpty ? 'unknown' : theme.author} · '
                  'v${theme.version} · ${_variantLabel(theme.variant)}'
                  '${theme.license.isEmpty ? '' : ' · ${theme.license}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (installed != null && !hasUpdate)
            const StudioButton(
              label: 'Installed',
              icon: CupertinoIcons.checkmark,
              kind: StudioButtonKind.ghost,
              compact: true,
              onPressed: null,
            )
          else
            StudioButton(
              label: hasUpdate ? 'Update' : 'Install',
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

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

bool _matches(m.Theme theme, String query) {
  return theme.name.toLowerCase().contains(query) ||
      theme.author.toLowerCase().contains(query) ||
      theme.description.toLowerCase().contains(query) ||
      theme.tags.any((tag) => tag.toLowerCase().contains(query));
}

m.Theme? _installedTheme(List<m.Theme> themes, String id) {
  for (final t in themes) {
    if (t.id == id) return t;
  }
  return null;
}

/// Compares two semver-ish version strings; positive when [a] is newer.
int _compareVersions(String a, String b) {
  final pa = a.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  final pb = b.split('.').map((s) => int.tryParse(s) ?? 0).toList();
  for (var i = 0; i < pa.length || i < pb.length; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x - y;
  }
  return 0;
}

String _variantLabel(m.ThemeVariant v) =>
    v.name.isEmpty ? v.name : '${v.name[0].toUpperCase()}${v.name.substring(1)}';
