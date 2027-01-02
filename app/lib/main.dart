import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/legacy.dart';

import 'bridge/api.dart' as api;
import 'bridge/models.dart';
import 'services/bridge_loader.dart';
import 'state/auth_store.dart';
import 'state/settings_store.dart';
import 'state/update_store.dart';
import 'state/varta_store.dart';
import 'state/workflow_store.dart';
import 'state/workspace_store.dart';
import 'ui/studio_ui.dart';
import 'utils/request_helpers.dart';
import 'widgets/address_bar.dart';
import 'widgets/code_snippet_modal.dart';
import 'widgets/command_palette.dart';
import 'widgets/empty_state.dart';
import 'widgets/environment_modal.dart';
import 'widgets/graphql_panel.dart';
import 'widgets/grpc_panel.dart';
import 'widgets/history_drawer.dart';
import 'widgets/import_export_modal.dart';
import 'widgets/new_request_save_modal.dart';
import 'widgets/request_panel.dart';
import 'widgets/response_panel.dart';
import 'widgets/settings_modal.dart';
import 'widgets/sidebar.dart';
import 'widgets/tab_strip.dart';
import 'widgets/theme_picker_modal.dart';
import 'widgets/titlebar.dart';
import 'widgets/updater_overlay.dart';
import 'widgets/workflow_editor.dart';
import 'widgets/ws_panel.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Desktop window setup (frameless with custom titlebar & min/max/close buttons)
  if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(1320, 840),
      minimumSize: Size(920, 620),
      center: true,
      title: 'Veyak',
      titleBarStyle: TitleBarStyle.hidden,
      backgroundColor: Color(0x00000000),
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  await BridgeLoader.ensureInitialized();

  // Android/iOS have no XDG app-data dir — CoreState::init_default() can't
  // resolve one there, so pass the app's documents directory explicitly.
  String? dataDir;
  if (Platform.isAndroid || Platform.isIOS) {
    dataDir = (await getApplicationDocumentsDirectory()).path;
  }
  await api.coreInit(dataDir: dataDir);

  final settingsStore = SettingsStore();
  final authStore = AuthStore();
  final workspaceStore = WorkspaceStore();
  final vartaStore = VartaStore(workspaceStore: workspaceStore);
  final updateStore = UpdateStore();
  final workflowStore = WorkflowStore();

  vartaStore.startEventListener();

  // Handle initial deep-link CLI arg (e.g. `veyak://theme/install?theme_id=...`)
  final cliDeepLink = args
      .where((a) => a.toLowerCase().startsWith('veyak://'))
      .firstOrNullCheck;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settingsStore),
        ChangeNotifierProvider.value(value: authStore),
        ChangeNotifierProvider.value(value: workspaceStore),
        ChangeNotifierProvider.value(value: vartaStore),
        ChangeNotifierProvider.value(value: updateStore),
        ChangeNotifierProvider.value(value: workflowStore),
      ],
      child: VeyakApp(initialDeepLink: cliDeepLink),
    ),
  );

  // Hydrate initial stores concurrently after first frame, then restore the
  // previous session's tabs so the app reopens exactly as it was closed.
  unawaited(Future.wait([
    settingsStore.fetchSettings(),
    authStore.init(),
    workspaceStore.bootstrap(),
    vartaStore.fetchHistory(),
  ]).then((_) async {
    await vartaStore.restoreSession();
    if (cliDeepLink != null) {
      await workspaceStore.handleDeepLink(cliDeepLink);
    }
  }));
}

extension _FirstOrNullStr on Iterable<String> {
  String? get firstOrNullCheck => isEmpty ? null : first;
}

class VeyakApp extends StatefulWidget {
  final String? initialDeepLink;
  const VeyakApp({super.key, this.initialDeepLink});

  @override
  State<VeyakApp> createState() => _VeyakAppState();
}

class _VeyakAppState extends State<VeyakApp> {
  StreamSubscription<Uri>? _linkSub;
  late final String? _initialHandledLink =
      widget.initialDeepLink?.trim().toLowerCase();

  @override
  void initState() {
    super.initState();
    _initDeepLinks();
  }

  Future<void> _initDeepLinks() async {
    try {
      final appLinks = AppLinks();
      final initial = await appLinks.getInitialLink();
      if (initial != null && mounted) {
        final normalized = initial.toString().trim().toLowerCase();
        if (_initialHandledLink == null || normalized != _initialHandledLink) {
          _handleIncomingUri(initial);
        }
      }
      _linkSub = appLinks.uriLinkStream.listen((uri) {
        if (mounted) _handleIncomingUri(uri);
      });
    } catch (_) {
      // Desktop platforms without URI registration fall back gracefully
    }
  }

  void _handleIncomingUri(Uri uri) {
    final raw = uri.toString();
    if (raw.toLowerCase().startsWith('veyak://')) {
      context.read<WorkspaceStore>().handleDeepLink(raw);
    }
  }

  @override
  void dispose() {
    _linkSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wsStore = context.watch<WorkspaceStore>();
    final settings = context.watch<SettingsStore>();
    final tokens = StudioTheme.fromModel(
      wsStore.effectiveTheme,
      settings.settings?.font,
    );

    return CupertinoApp(
      title: 'Veyak',
      debugShowCheckedModeBanner: false,
      theme: tokens.toCupertinoThemeData(),
      builder: (context, child) => StudioThemeScope(
        tokens: tokens,
        child: DefaultSelectionStyle(
          cursorColor: tokens.primary,
          selectionColor: tokens.primary.withAlpha(77),
          child: DefaultTextStyle(
            style: TextStyle(
              color: tokens.textPrimary,
              fontSize: 13,
              fontFamily:
                  tokens.appFontFamily.isEmpty ? null : tokens.appFontFamily,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      home: const StudioMainShell(),
    );
  }
}

class StudioMainShell extends StatefulWidget {
  const StudioMainShell({super.key});

  @override
  State<StudioMainShell> createState() => _StudioMainShellState();
}

class _StudioMainShellState extends State<StudioMainShell> {
  bool _graphqlDocsOpen = false;
  double _splitRatio = 0.5;

  // Ctrl+K chord state: Ctrl+K opens the palette and arms the chord;
  // Ctrl+T within the window opens the theme switcher instead of a tab.
  bool _chordArmed = false;
  Timer? _chordTimer;

  @override
  void dispose() {
    _chordTimer?.cancel();
    super.dispose();
  }

  void _onCtrlK(VartaStore varta) {
    varta.toggleCommandPalette();
    _chordArmed = true;
    _chordTimer?.cancel();
    _chordTimer = Timer(const Duration(milliseconds: 1500), () {
      _chordArmed = false;
    });
  }

  void _onCtrlT(VartaStore varta) {
    if (_chordArmed) {
      _chordArmed = false;
      _chordTimer?.cancel();
      if (varta.isCommandPaletteOpen) varta.toggleCommandPalette(false);
      varta.openThemePicker();
      return;
    }
    varta.newTab(RequestProtocol.rest);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final wsStore = context.watch<WorkspaceStore>();
    final settings = context.watch<SettingsStore>();
    final update = context.watch<UpdateStore>();
    final workflows = context.watch<WorkflowStore>();
    final activeTab = varta.activeTab;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _onCtrlK(varta),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _onCtrlK(varta),
        const SingleActivator(LogicalKeyboardKey.keyP, control: true): () =>
            varta.toggleCommandPalette(),
        const SingleActivator(LogicalKeyboardKey.keyT, control: true): () =>
            _onCtrlT(varta),
        const SingleActivator(LogicalKeyboardKey.keyW, control: true): () {
          final tab = varta.activeTab;
          if (tab == null) return;
          // Guard unsaved work, same as the tab's close button.
          if (tab.isDirty) {
            showStudioConfirm(
              context,
              title: 'Close unsaved request?',
              message:
                  '"${requestName(tab.request)}" has unsaved changes that will be lost.',
              confirmLabel: 'Discard changes',
              destructive: true,
            ).then((discard) {
              if (discard) varta.closeTab(tab.id);
            });
          } else {
            varta.closeTab(tab.id);
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            varta.saveActiveRequest(),
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () =>
            sendActiveTab(varta),
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () =>
            varta.toggleHistory(),
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
            settings.toggleSidebar(),
        const SingleActivator(LogicalKeyboardKey.comma, control: true): () =>
            settings.openSettings(),
        const SingleActivator(LogicalKeyboardKey.keyT,
                control: true, alt: true):
            () => varta.openThemePicker(),
        // Esc closes the topmost overlay, as documented in Settings →
        // Shortcuts.
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (varta.isCommandPaletteOpen) {
            varta.toggleCommandPalette(false);
          } else if (varta.isEnvEditorOpen) {
            varta.closeEnvEditor();
          } else if (settings.isSettingsOpen) {
            settings.closeSettings();
          } else if (varta.isThemePickerOpen) {
            varta.closeThemePicker();
          } else if (wsStore.isInstallThemeModalOpen) {
            wsStore.closeInstallThemeModal();
          } else if (varta.isImportModalOpen) {
            varta.closeImportModal();
          } else if (varta.isExportModalOpen) {
            varta.closeExportModal();
          } else if (varta.isCodeSnippetOpen) {
            varta.closeCodeSnippetModal();
          } else if (varta.isNewReqSaveOpen) {
            varta.closeNewReqSaveModal();
          } else if (varta.isHistoryOpen) {
            varta.toggleHistory(false);
          } else if (_graphqlDocsOpen) {
            setState(() => _graphqlDocsOpen = false);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Container(
          color: t.bg,
          child: Stack(
            children: [
              Column(
                children: [
                  const StudioTitleBar(),
                  Expanded(
                    child: Row(
                      children: [
                        const StudioSidebar(),
                        Expanded(
                          child: workflows.sidebarMode ==
                                  SidebarMode.workflows
                              ? const WorkflowEditor()
                              : Column(
                                  children: [
                                    const StudioTabStrip(),
                                    if (activeTab != null) ...[
                                      StudioAddressBar(
                                        key: ValueKey('addr_${activeTab.id}'),
                                        tab: activeTab,
                                        onOpenGraphQlDocs: () => setState(() =>
                                            _graphqlDocsOpen = !_graphqlDocsOpen),
                                      ),
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: _StudioSplitPane(
                                                tab: activeTab,
                                                splitAxis: settings.splitAxis,
                                                splitRatio: _splitRatio,
                                                onSplitRatioChanged: (r) =>
                                                    setState(() => _splitRatio =
                                                        r.clamp(0.25, 0.75)),
                                              ),
                                            ),
                                            if (_graphqlDocsOpen &&
                                                protocolOf(activeTab.request) ==
                                                    RequestProtocol.graphql)
                                              GraphQlDocsDrawer(
                                                tab: activeTab,
                                                onClose: () => setState(() =>
                                                    _graphqlDocsOpen = false),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ] else
                                      const Expanded(child: StudioEmptyState()),
                                  ],
                                ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (varta.isHistoryOpen) const GlobalHistoryDrawer(),
              if (varta.isCommandPaletteOpen) const CommandPaletteOverlay(),
              if (varta.isEnvEditorOpen) const EnvironmentModal(),
              if (settings.isSettingsOpen) const SettingsModal(),
              if (varta.isThemePickerOpen) const ThemePickerModal(),
              if (wsStore.isInstallThemeModalOpen) const ThemeInstallModal(),
              if (varta.isImportModalOpen) const ImportModal(),
              if (varta.isExportModalOpen) const ExportModal(),
              if (varta.isCodeSnippetOpen) const CodeSnippetModal(),
              if (varta.isNewReqSaveOpen) const NewRequestSaveModal(),
              if (update.showOverlay) const UpdaterOverlay(),
              // Error toasts: store errors must never be silent. When both
              // stores error at once, stack them instead of overlapping.
              if (wsStore.error != null)
                _ErrorToast(
                  message: wsStore.error!,
                  onDismiss: wsStore.clearError,
                  bottomOffset: varta.error != null ? 64 : 16,
                ),
              if (varta.error != null)
                _ErrorToast(
                  message: varta.error!,
                  onDismiss: varta.clearError,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bottom-right error toast that auto-dismisses after 6 seconds.
class _ErrorToast extends StatefulWidget {
  final String message;
  final VoidCallback onDismiss;
  final double bottomOffset;
  const _ErrorToast(
      {required this.message, required this.onDismiss, this.bottomOffset = 16});

  @override
  State<_ErrorToast> createState() => _ErrorToastState();
}

class _ErrorToastState extends State<_ErrorToast> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 6), widget.onDismiss);
  }

  @override
  void didUpdateWidget(_ErrorToast old) {
    super.didUpdateWidget(old);
    if (old.message != widget.message) {
      _timer?.cancel();
      _timer = Timer(const Duration(seconds: 6), widget.onDismiss);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Positioned(
      right: 16,
      bottom: widget.bottomOffset,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: t.panelRaised,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(color: t.error.withValues(alpha: 0.5)),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 24)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.exclamationmark_circle_fill,
                size: 15, color: t.error),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                widget.message,
                style: TextStyle(color: t.textPrimary, fontSize: 12),
              ),
            ),
            const SizedBox(width: 8),
            StudioIconButton(
              icon: CupertinoIcons.xmark,
              tooltip: 'Dismiss',
              size: 22,
              onTap: widget.onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}

class _StudioSplitPane extends StatelessWidget {
  final RequestTabState tab;
  final Axis splitAxis;
  final double splitRatio;
  final ValueChanged<double> onSplitRatioChanged;

  const _StudioSplitPane({
    required this.tab,
    required this.splitAxis,
    required this.splitRatio,
    required this.onSplitRatioChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final proto = protocolOf(tab.request);

    if (proto == RequestProtocol.ws) {
      return WebSocketWorkspace(key: ValueKey('ws_${tab.id}'), tab: tab);
    }

    final reqPane = switch (proto) {
      RequestProtocol.grpc =>
        GrpcRequestPanel(key: ValueKey('grpc_${tab.id}'), tab: tab),
      RequestProtocol.graphql =>
        GraphQlRequestPanel(key: ValueKey('gql_${tab.id}'), tab: tab),
      _ => RestRequestPanel(
          key: ValueKey('rest_${tab.id}'),
          request: (tab.request as RequestItem_Http).field0,
        ),
    };
    final resPane = StudioResponsePanel(
      key: ValueKey('resp_${tab.id}'),
      tab: tab,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final total = splitAxis == Axis.horizontal
            ? constraints.maxWidth
            : constraints.maxHeight;
        const dividerSize = 5.0;
        final usable = (total - dividerSize).clamp(100.0, double.infinity);
        final firstExtent = usable * splitRatio;
        final secondExtent = usable - firstExtent;

        final divider = MouseRegion(
          cursor: splitAxis == Axis.horizontal
              ? SystemMouseCursors.resizeLeftRight
              : SystemMouseCursors.resizeUpDown,
          child: GestureDetector(
            onHorizontalDragUpdate: splitAxis == Axis.horizontal
                ? (d) =>
                    onSplitRatioChanged(splitRatio + d.delta.dx / usable)
                : null,
            onVerticalDragUpdate: splitAxis == Axis.vertical
                ? (d) =>
                    onSplitRatioChanged(splitRatio + d.delta.dy / usable)
                : null,
            child: Container(
              width: splitAxis == Axis.horizontal ? dividerSize : null,
              height: splitAxis == Axis.vertical ? dividerSize : null,
              color: t.borderMuted,
            ),
          ),
        );

        if (splitAxis == Axis.horizontal) {
          return Row(
            children: [
              SizedBox(width: firstExtent, child: reqPane),
              divider,
              SizedBox(width: secondExtent, child: resPane),
            ],
          );
        }

        return Column(
          children: [
            SizedBox(height: firstExtent, child: reqPane),
            divider,
            SizedBox(height: secondExtent, child: resPane),
          ],
        );
      },
    );
  }
}
