import 'dart:io';

import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../state/auth_store.dart';
import '../state/settings_store.dart';
import '../state/update_store.dart';
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import 'pickers.dart';

/// Fresh Studio titlebar — brand mark, workspace name, account and the
/// frameless window controls. The whole bar is a drag-to-move area.
class StudioTitleBar extends StatefulWidget {
  const StudioTitleBar({super.key});

  @override
  State<StudioTitleBar> createState() => _StudioTitleBarState();
}

class _StudioTitleBarState extends State<StudioTitleBar> with WindowListener {
  bool _maximized = false;

  bool get _isDesktop =>
      Platform.isLinux || Platform.isMacOS || Platform.isWindows;

  /// macOS keeps its native traffic-light buttons (close/min/max, left side)
  /// even with TitleBarStyle.hidden — custom controls would duplicate them.
  bool get _needsCustomWindowControls => Platform.isLinux || Platform.isWindows;

  @override
  void initState() {
    super.initState();
    if (_isDesktop) {
      windowManager.addListener(this);
      windowManager.isMaximized().then((v) {
        if (mounted) setState(() => _maximized = v);
      });
    }
  }

  @override
  void dispose() {
    if (_isDesktop) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  Future<void> _toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final auth = context.watch<AuthStore>();
    final update = context.watch<UpdateStore>();
    final varta = context.read<VartaStore>();
    final settings = context.read<SettingsStore>();

    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(bottom: BorderSide(color: t.borderMuted)),
      ),
      child: DragToMoveArea(
        child: Stack(
          children: [
            Row(
              children: [
                // On macOS the native traffic-light buttons overlay the left
                // ~78px of the titlebar — keep content clear of them.
                SizedBox(width: Platform.isMacOS ? 78 : 12),
                // Brand mark
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: Image.asset(
                    'assets/icon.png',
                    width: 20,
                    height: 20,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Veyak',
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(width: 14),
                // Context pickers: workspace / collection / environment
                const WorkspaceDropdown(),
                const SizedBox(width: 6),
                const CollectionDropdown(),
                const _CollectionIoButtons(),
                const SizedBox(width: 6),
                const EnvironmentDropdown(),
                const Spacer(),
                if (update.updateAvailable && !update.showOverlay)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: StudioChip(
                      label: 'Update available',
                      color: t.secondary,
                      onTap: () => update.checkForUpdate(silent: false),
                    ),
                  ),
                StudioIconButton(
                  icon: CupertinoIcons.clock,
                  tooltip: 'History (Ctrl+H)',
                  onTap: () => varta.toggleHistory(),
                ),
                StudioIconButton(
                  icon: CupertinoIcons.paintbrush,
                  tooltip: 'Themes (Ctrl+Alt+T)',
                  onTap: () => varta.openThemePicker(),
                ),
                StudioIconButton(
                  icon: CupertinoIcons.gear,
                  tooltip: 'Settings (Ctrl+,)',
                  onTap: () => settings.openSettings(),
                ),
                const SizedBox(width: 4),
                _AccountButton(auth: auth),
                const SizedBox(width: 4),
                if (_needsCustomWindowControls) ...[
                  _WindowButton(
                    icon: CupertinoIcons.minus,
                    onTap: () => windowManager.minimize(),
                  ),
                  _WindowButton(
                    icon: _maximized
                        ? CupertinoIcons.square_stack_3d_up
                        : CupertinoIcons.square,
                    onTap: _toggleMaximize,
                  ),
                  _WindowButton(
                    icon: CupertinoIcons.xmark,
                    danger: true,
                    onTap: () => windowManager.close(),
                  ),
                  const SizedBox(width: 6),
                ] else
                  const SizedBox(width: 12),
              ],
            ),
            // Global search, centered in the titlebar — swapped for the
            // theme preview bar while a theme preview is live.
            Center(
              child: context.watch<WorkspaceStore>().previewedTheme != null &&
                      context.watch<WorkspaceStore>().previewedTheme!.id !=
                          context.watch<WorkspaceStore>().activeThemeId
                  ? const _ThemePreviewBar()
                  : const _GlobalSearchButton(),
            ),
          ],
        ),
      ),
    );
  }
}

/// One-click import/export for the active collection — the two most common
/// collection operations, pulled out of the dropdown so they stay visible.
class _CollectionIoButtons extends StatelessWidget {
  const _CollectionIoButtons();

  @override
  Widget build(BuildContext context) {
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();
    final activeId = ws.activeCollectionId;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StudioIconButton(
          icon: CupertinoIcons.square_arrow_down,
          tooltip: 'Import into collection',
          onTap: activeId == null
              ? null
              : () => varta.openImportModal(activeId),
        ),
        StudioIconButton(
          icon: CupertinoIcons.square_arrow_up,
          tooltip: 'Export collection',
          onTap: activeId == null
              ? null
              : () => varta.openExportModal(
                    ExportModalTarget(
                        kind: ExportTargetKind.collection, id: activeId),
                  ),
        ),
      ],
    );
  }
}

/// Search-styled pill in the titlebar that opens the command palette,
/// mirroring the React UI's global search entry point.
class _GlobalSearchButton extends StatefulWidget {
  const _GlobalSearchButton();

  @override
  State<_GlobalSearchButton> createState() => _GlobalSearchButtonState();
}

class _GlobalSearchButtonState extends State<_GlobalSearchButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () => context.read<VartaStore>().toggleCommandPalette(true),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: 220,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : t.bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _hover ? t.border : t.borderMuted),
          ),
          child: Row(
            children: [
              Icon(CupertinoIcons.search, size: 12, color: t.textMuted),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Search or jump to…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.textMuted, fontSize: 11.5),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: t.panelRaised,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: t.borderMuted),
                ),
                child: Text(
                  'Ctrl K',
                  style: TextStyle(
                    color: t.textMuted,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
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

/// Live theme-preview bar shown in place of the global search pill while a
/// theme is being previewed — Apply keeps it, Revert restores the previous.
class _ThemePreviewBar extends StatelessWidget {
  const _ThemePreviewBar();

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final preview = ws.previewedTheme;
    if (preview == null) return const SizedBox.shrink();

    final isPendingInstall = ws.pendingTheme != null ||
        ws.pendingThemeId != null ||
        !ws.themes.any((th) => th.id == preview.id);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: t.primary.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: t.primary.withAlpha(110)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.sparkles, size: 12, color: t.primary),
          const SizedBox(width: 6),
          Text(
            'Preview:',
            style: TextStyle(color: t.textMuted, fontSize: 11),
          ),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              preview.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: t.textPrimary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          StudioButton(
            label: ws.isInstallingTheme ? 'Applying…' : 'Apply theme',
            icon: CupertinoIcons.checkmark,
            kind: StudioButtonKind.primary,
            compact: true,
            busy: ws.isInstallingTheme,
            onPressed: () async {
              if (isPendingInstall) {
                await ws.confirmInstallTheme();
              } else {
                await ws.setActiveThemeId(preview.id);
              }
            },
          ),
          const SizedBox(width: 6),
          StudioButton(
            label: 'Revert',
            icon: CupertinoIcons.xmark,
            kind: StudioButtonKind.ghost,
            compact: true,
            onPressed:
                ws.isInstallingTheme ? null : () => ws.revertThemePreview(),
          ),
        ],
      ),
    );
  }
}

class _AccountButton extends StatelessWidget {
  final AuthStore auth;
  const _AccountButton({required this.auth});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (auth.isAuthenticated && auth.user != null) {
      final user = auth.user!;
      final name = (user.name?.isNotEmpty == true)
          ? user.name!
          : (user.email ?? 'Account');
      final email = user.email;
      final picture = user.picture;
      return Builder(
        builder: (ctx) => GestureDetector(
          onTap: () => showStudioMenu(
            ctx,
            [
              StudioMenuItem(label: name, icon: CupertinoIcons.person),
              if (email != null && email.isNotEmpty)
                StudioMenuItem(
                  label: email,
                  icon: CupertinoIcons.envelope,
                ),
              const StudioMenuItem.divider(),
              StudioMenuItem(
                label: 'Settings',
                icon: CupertinoIcons.gear,
                onTap: () =>
                    context.read<SettingsStore>().openSettings(),
              ),
              StudioMenuItem(
                label: 'Sign out',
                icon: CupertinoIcons.square_arrow_right,
                destructive: true,
                onTap: auth.logout,
              ),
            ],
            alignRight: true,
          ),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: t.borderMuted),
              ),
              child: _Avatar(picture: picture, name: name),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: StudioButton(
        label: auth.isLoading ? 'Signing in…' : 'Sign in',
        compact: true,
        kind: StudioButtonKind.ghost,
        onPressed: auth.isLoading ? null : auth.login,
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? picture;
  final String name;
  const _Avatar({required this.picture, required this.name});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final url = picture;
    final fallback = Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        gradient: t.brandGradient,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: const TextStyle(
            color: Color(0xFFFFFFFF),
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
    if (url == null || url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Image.network(
        url,
        width: 20,
        height: 20,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback,
        loadingBuilder: (_, child, progress) =>
            progress == null ? child : fallback,
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  const _WindowButton({
    required this.icon,
    required this.onTap,
    this.danger = false,
  });

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          width: 40,
          height: 42,
          color: _hover
              ? (widget.danger ? t.error : t.panelRaised)
              : const Color(0x00000000),
          child: Icon(
            widget.icon,
            size: 14,
            color: _hover && widget.danger
                ? const Color(0xFFFFFFFF)
                : t.textSecondary,
          ),
        ),
      ),
    );
  }
}
