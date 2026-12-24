import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bridge/models.dart';
import '../state/settings_store.dart';
import '../state/update_store.dart';
import '../ui/studio_ui.dart';

enum _SettingsSection { general, network, typography, mcp, shortcuts, about }

/// Fresh Studio settings — a sectioned preferences dialog with a nav rail,
/// grouped cards and a sticky action footer.
class SettingsModal extends StatefulWidget {
  const SettingsModal({super.key});

  @override
  State<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends State<SettingsModal> {
  _SettingsSection _section = _SettingsSection.general;

  late bool _followRedirects;
  late bool _verifySsl;
  late final TextEditingController _maxRedirects;
  late final TextEditingController _timeoutMs;
  late final TextEditingController _userAgent;
  late final TextEditingController _proxyUrl;
  late final TextEditingController _fontSize;
  late final TextEditingController _lineHeight;
  late bool _ligatures;
  String? _monoFont;
  bool _initialized = false;
  bool _savedFlash = false;

  @override
  void dispose() {
    if (_initialized) {
      _maxRedirects.dispose();
      _timeoutMs.dispose();
      _userAgent.dispose();
      _proxyUrl.dispose();
      _fontSize.dispose();
      _lineHeight.dispose();
    }
    super.dispose();
  }

  void _init(AppSettings s) {
    _followRedirects = s.followRedirects;
    _verifySsl = s.verifySslCertificates;
    _maxRedirects = TextEditingController(text: s.maxRedirects.toString());
    _timeoutMs = TextEditingController(text: s.timeoutMs.toString());
    _userAgent = TextEditingController(text: s.userAgent);
    _proxyUrl = TextEditingController(text: s.proxyUrl ?? '');
    _fontSize = TextEditingController(text: s.font.fontSize.toString());
    _lineHeight = TextEditingController(text: s.font.lineHeight.toString());
    _ligatures = s.font.enableLigatures;
    _monoFont = s.font.fontFamily;
    _initialized = true;
  }

  Future<void> _save(SettingsStore store) async {
    final cur = store.settings;
    if (cur == null) return;
    final next = AppSettings(
      followRedirects: _followRedirects,
      maxRedirects: int.tryParse(_maxRedirects.text) ?? cur.maxRedirects,
      verifySslCertificates: _verifySsl,
      timeoutMs:
          BigInt.from(int.tryParse(_timeoutMs.text) ?? cur.timeoutMs.toInt()),
      userAgent: _userAgent.text,
      workflowRunRetention: cur.workflowRunRetention,
      proxyUrl: _proxyUrl.text.trim().isEmpty ? null : _proxyUrl.text.trim(),
      font: FontSettings(
        appFontFamily: cur.font.appFontFamily,
        fontFamily: _monoFont ?? cur.font.fontFamily,
        customFontPath: cur.font.customFontPath,
        fontSize: int.tryParse(_fontSize.text) ?? cur.font.fontSize,
        lineHeight: double.tryParse(_lineHeight.text) ?? cur.font.lineHeight,
        enableLigatures: _ligatures,
      ),
      mcp: cur.mcp,
    );
    await store.updateSettings(next, close: false);
    if (mounted && store.error == null) {
      setState(() => _savedFlash = true);
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) setState(() => _savedFlash = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.watch<SettingsStore>();
    final settings = store.settings;

    if (settings != null && !_initialized) {
      _init(settings);
    }

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => store.closeSettings(),
            child: Container(color: const Color(0xB3000000)),
          ),
        ),
        Center(
          child: Container(
            width: 720,
            height: 560,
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
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _NavRail(
                        section: _section,
                        onSelect: (s) => setState(() => _section = s),
                        onClose: () => store.closeSettings(),
                      ),
                      Container(width: 1, color: t.borderMuted),
                      Expanded(
                        child: !_initialized
                            ? const Center(child: StudioSpinner(size: 20))
                            : SingleChildScrollView(
                                padding: const EdgeInsets.all(20),
                                child: _sectionContent(store),
                              ),
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: t.borderMuted),
                _Footer(
                  store: store,
                  savedFlash: _savedFlash,
                  onSave: _initialized ? () => _save(store) : null,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _sectionContent(SettingsStore store) {
    switch (_section) {
      case _SettingsSection.general:
        return _GeneralSection(store: store);
      case _SettingsSection.network:
        return _NetworkSection(
          followRedirects: _followRedirects,
          verifySsl: _verifySsl,
          maxRedirects: _maxRedirects,
          timeoutMs: _timeoutMs,
          userAgent: _userAgent,
          proxyUrl: _proxyUrl,
          onFollowRedirects: (v) => setState(() => _followRedirects = v),
          onVerifySsl: (v) => setState(() => _verifySsl = v),
        );
      case _SettingsSection.typography:
        return _TypographySection(
          store: store,
          fonts: store.systemFonts,
          monoFont: _monoFont,
          fontSize: _fontSize,
          lineHeight: _lineHeight,
          ligatures: _ligatures,
          onMonoFont: (v) => setState(() => _monoFont = v),
          onLigatures: (v) => setState(() => _ligatures = v),
        );
      case _SettingsSection.mcp:
        return _McpSection(store: store);
      case _SettingsSection.shortcuts:
        return const _ShortcutsSection();
      case _SettingsSection.about:
        return const _AboutSection();
    }
  }
}

// ---------------------------------------------------------------------------
// Nav rail
// ---------------------------------------------------------------------------

class _NavRail extends StatelessWidget {
  final _SettingsSection section;
  final ValueChanged<_SettingsSection> onSelect;
  final VoidCallback onClose;

  const _NavRail({
    required this.section,
    required this.onSelect,
    required this.onClose,
  });

  static const _items = [
    (_SettingsSection.general, 'General', CupertinoIcons.square_grid_2x2),
    (_SettingsSection.network, 'Network', CupertinoIcons.globe),
    (_SettingsSection.typography, 'Typography', CupertinoIcons.textformat),
    (_SettingsSection.mcp, 'MCP Server', CupertinoIcons.link),
    (_SettingsSection.shortcuts, 'Shortcuts', CupertinoIcons.keyboard),
    (_SettingsSection.about, 'About', CupertinoIcons.info_circle),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return SizedBox(
      width: 168,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Settings',
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                StudioIconButton(
                  icon: CupertinoIcons.xmark,
                  tooltip: 'Close',
                  onTap: onClose,
                ),
              ],
            ),
          ),
          for (final (value, label, icon) in _items)
            _NavItem(
              label: label,
              icon: icon,
              selected: section == value,
              onTap: () => onSelect(value),
            ),
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? t.primary.withAlpha(26)
                : _hover
                    ? t.panelRaised
                    : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 14,
                color: widget.selected ? t.primary : t.textSecondary,
              ),
              const SizedBox(width: 9),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.selected ? t.textPrimary : t.textSecondary,
                  fontSize: 12.5,
                  fontWeight:
                      widget.selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Section card + shared rows
// ---------------------------------------------------------------------------

class _SettingsCard extends StatelessWidget {
  final String title;
  final String? description;
  final List<Widget> children;

  const _SettingsCard({
    required this.title,
    required this.children,
    this.description,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.panelRaised,
        borderRadius: BorderRadius.circular(t.radiusLg),
        border: Border.all(color: t.borderMuted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              color: t.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (description != null) ...[
            const SizedBox(height: 3),
            Text(
              description!,
              style: TextStyle(
                color: t.textMuted,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ],
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _ToggleRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: TextStyle(color: t.textMuted, fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
          StudioToggle(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String hint;
  const _LabeledField({
    required this.label,
    required this.controller,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
          const SizedBox(height: 5),
          StudioField(
            controller: controller,
            hint: hint,
            mono: true,
            dense: true,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Sections
// ---------------------------------------------------------------------------

class _GeneralSection extends StatelessWidget {
  final SettingsStore store;
  const _GeneralSection({required this.store});

  @override
  Widget build(BuildContext context) {
    return _SettingsCard(
      title: 'Workspace layout',
      description:
          'Choose how the request and response panes are arranged in the main window.',
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Request / response split',
                style: TextStyle(
                  color: context.studio.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            StudioSegmented<Axis>(
              options: const [
                (Axis.horizontal, 'Side by side'),
                (Axis.vertical, 'Stacked'),
              ],
              selected: store.splitAxis,
              onSelect: (axis) => store.setSplitAxis(axis),
            ),
          ],
        ),
      ],
    );
  }
}

class _NetworkSection extends StatelessWidget {
  final bool followRedirects;
  final bool verifySsl;
  final TextEditingController maxRedirects;
  final TextEditingController timeoutMs;
  final TextEditingController userAgent;
  final TextEditingController proxyUrl;
  final ValueChanged<bool> onFollowRedirects;
  final ValueChanged<bool> onVerifySsl;

  const _NetworkSection({
    required this.followRedirects,
    required this.verifySsl,
    required this.maxRedirects,
    required this.timeoutMs,
    required this.userAgent,
    required this.proxyUrl,
    required this.onFollowRedirects,
    required this.onVerifySsl,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsCard(
          title: 'Redirects & TLS',
          description:
              'Control how the HTTP client follows redirects and validates certificates.',
          children: [
            _ToggleRow(
              label: 'Follow redirects',
              subtitle: 'Automatically follow 3xx responses.',
              value: followRedirects,
              onChanged: onFollowRedirects,
            ),
            _ToggleRow(
              label: 'Validate SSL certificates',
              subtitle:
                  'Disable only for local development with self-signed certs.',
              value: verifySsl,
              onChanged: onVerifySsl,
            ),
            Row(
              children: [
                Expanded(
                  child: _LabeledField(
                    label: 'MAX REDIRECTS',
                    controller: maxRedirects,
                    hint: '10',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _LabeledField(
                    label: 'TIMEOUT (MS)',
                    controller: timeoutMs,
                    hint: '30000',
                  ),
                ),
              ],
            ),
          ],
        ),
        _SettingsCard(
          title: 'Identity & proxy',
          description:
              'Override the User-Agent header and route traffic through a proxy.',
          children: [
            _LabeledField(
              label: 'USER AGENT',
              controller: userAgent,
              hint: 'Veyak/0.8',
            ),
            _LabeledField(
              label: 'PROXY URL',
              controller: proxyUrl,
              hint: 'http://127.0.0.1:8080 (optional)',
            ),
          ],
        ),
      ],
    );
  }
}

class _TypographySection extends StatelessWidget {
  final SettingsStore store;
  final List<String> fonts;
  final String? monoFont;
  final TextEditingController fontSize;
  final TextEditingController lineHeight;
  final bool ligatures;
  final ValueChanged<String> onMonoFont;
  final ValueChanged<bool> onLigatures;

  const _TypographySection({
    required this.store,
    required this.fonts,
    required this.monoFont,
    required this.fontSize,
    required this.lineHeight,
    required this.ligatures,
    required this.onMonoFont,
    required this.onLigatures,
  });

  Future<void> _pickCustomFont(BuildContext context) async {
    final file = await FilePicker.pickFile(
      dialogTitle: 'Select a font file',
      type: FileType.custom,
      allowedExtensions: ['ttf', 'otf', 'woff', 'woff2'],
    );
    final path = file?.path;
    if (path == null) return;
    final family =
        path.split(RegExp(r'[/\\]')).last.replaceAll(RegExp(r'\.[^.]+$'), '');
    await store.updateFontSettings(
      fontFamily: family,
      customFontPath: path,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final customPath = store.settings?.font.customFontPath;
    final appFont = store.settings?.font.appFontFamily ?? '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsCard(
          title: 'Interface font',
          description:
              'Font used across the app interface. Defaults to the system font.',
          children: [
            _FontDropdown(
              label: 'APP FONT',
              fonts: ['System UI', ...fonts],
              value: appFont.isEmpty ? 'System UI' : appFont,
              onChanged: (v) => store.updateFontSettings(
                appFontFamily: v == 'System UI' ? '' : v,
              ),
            ),
          ],
        ),
        _SettingsCard(
          title: 'Editor typography',
          description:
              'Font family, size and ligatures for code editors and response viewers.',
          children: [
            _FontDropdown(
              label: 'EDITOR FONT',
              fonts: ['monospace', ...fonts],
              value: (monoFont ?? 'monospace').split(',').first.trim(),
              onChanged: onMonoFont,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _LabeledField(
                    label: 'EDITOR FONT SIZE',
                    controller: fontSize,
                    hint: '13',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _LabeledField(
                    label: 'LINE HEIGHT',
                    controller: lineHeight,
                    hint: '1.5',
                  ),
                ),
              ],
            ),
            _ToggleRow(
              label: 'Font ligatures',
              subtitle:
                  'Render =>, != and similar sequences as ligatures.',
              value: ligatures,
              onChanged: onLigatures,
            ),
          ],
        ),
        _SettingsCard(
          title: 'Custom editor font',
          description:
              'Load a .ttf/.otf font file from disk and use it as the editor font.',
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    customPath == null
                        ? 'No custom font loaded'
                        : customPath.split(RegExp(r'[/\\]')).last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: customPath == null
                          ? t.textMuted
                          : t.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (customPath != null)
                  StudioButton(
                    label: 'Clear',
                    kind: StudioButtonKind.ghost,
                    compact: true,
                    onPressed: () =>
                        store.updateFontSettings(clearCustomFont: true),
                  ),
                const SizedBox(width: 8),
                StudioButton(
                  label: 'Choose font file…',
                  icon: CupertinoIcons.folder_open,
                  kind: StudioButtonKind.ghost,
                  compact: true,
                  onPressed: () => _pickCustomFont(context),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Embedded MCP server controls — toggle, port, live status and the
/// connection URL/snippet to paste into MCP clients.
class _McpSection extends StatefulWidget {
  final SettingsStore store;
  const _McpSection({required this.store});

  @override
  State<_McpSection> createState() => _McpSectionState();
}

class _McpSectionState extends State<_McpSection> {
  bool? _running;
  bool _copied = false;

  McpSettings get _mcp =>
      widget.store.settings?.mcp ??
      const McpSettings(enabled: false, port: 7331);

  String get _url => 'http://127.0.0.1:${_mcp.port}/mcp';

  @override
  void initState() {
    super.initState();
    _checkHealth();
  }

  Future<void> _checkHealth() async {
    final running = await _ping();
    if (mounted) setState(() => _running = running);
  }

  Future<bool> _ping() async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 2);
      try {
        final req = await client.getUrl(Uri.parse(
            'http://127.0.0.1:${_mcp.port}/health'));
        final resp = await req.close();
        return resp.statusCode == 200;
      } finally {
        client.close();
      }
    } catch (_) {
      return false;
    }
  }

  Future<void> _update({bool? enabled, int? port}) async {
    final cur = widget.store.settings;
    if (cur == null) return;
    final next = AppSettings(
      followRedirects: cur.followRedirects,
      maxRedirects: cur.maxRedirects,
      verifySslCertificates: cur.verifySslCertificates,
      timeoutMs: cur.timeoutMs,
      userAgent: cur.userAgent,
      proxyUrl: cur.proxyUrl,
      workflowRunRetention: cur.workflowRunRetention,
      font: cur.font,
      mcp: McpSettings(
        enabled: enabled ?? cur.mcp.enabled,
        port: port ?? cur.mcp.port,
      ),
    );
    // The core starts/stops the server as part of update_settings.
    await widget.store.updateSettings(next, close: false);
    // Give the server a moment to bind, then refresh the status dot.
    await Future.delayed(const Duration(milliseconds: 400));
    await _checkHealth();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final mcp = _mcp;
    final running = _running == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsCard(
          title: 'MCP server',
          description:
              'Let AI agents and MCP clients (Claude Desktop, Cursor, '
              'opencode, …) read and drive your workspaces, collections, '
              'requests, environments and history — and execute HTTP '
              'requests — directly from this app. No separate install.',
          children: [
            _ToggleRow(
              label: 'Enable MCP server',
              subtitle: 'Serves MCP over HTTP on 127.0.0.1 (loopback only).',
              value: mcp.enabled,
              onChanged: (v) => _update(enabled: v),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Status',
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: running
                        ? t.success
                        : _running == null
                            ? t.textMuted
                            : t.error,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  running
                      ? 'Running'
                      : _running == null
                          ? 'Checking…'
                          : 'Stopped',
                  style:
                      TextStyle(color: t.textSecondary, fontSize: 11.5),
                ),
                const Spacer(),
                StudioIconButton(
                  icon: CupertinoIcons.arrow_clockwise,
                  tooltip: 'Re-check status',
                  size: 24,
                  onTap: _checkHealth,
                ),
              ],
            ),
            const SizedBox(height: 10),
            _PortField(
              port: mcp.port,
              enabled: mcp.enabled,
              onSubmit: (p) => _update(port: p),
            ),
          ],
        ),
        _SettingsCard(
          title: 'Connect a client',
          description:
              'Point any MCP client that supports streamable HTTP at this URL:',
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.borderMuted),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: StudioSelectableText(
                      _url,
                      style: t.monoStyle.copyWith(
                          fontSize: 12, color: t.secondary),
                    ),
                  ),
                  StudioIconButton(
                    icon: _copied
                        ? CupertinoIcons.checkmark
                        : CupertinoIcons.doc_on_clipboard,
                    tooltip: _copied ? 'Copied!' : 'Copy URL',
                    color: _copied ? t.success : null,
                    size: 26,
                    onTap: () async {
                      await Clipboard.setData(
                          ClipboardData(text: _url));
                      setState(() => _copied = true);
                      Future.delayed(const Duration(seconds: 2), () {
                        if (mounted) setState(() => _copied = false);
                      });
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'opencode: { "mcp": { "veyak": { "type": "remote", "url": "$_url", "enabled": true } } }',
              style: t.monoStyle
                  .copyWith(fontSize: 10.5, color: t.textMuted),
            ),
          ],
        ),
      ],
    );
  }
}

class _PortField extends StatefulWidget {
  final int port;
  final bool enabled;
  final ValueChanged<int> onSubmit;
  const _PortField({
    required this.port,
    required this.enabled,
    required this.onSubmit,
  });

  @override
  State<_PortField> createState() => _PortFieldState();
}

class _PortFieldState extends State<_PortField> {
  late final TextEditingController _c =
      TextEditingController(text: widget.port.toString());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Port',
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'Restart the server after changing this.',
                style: TextStyle(color: t.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
        SizedBox(
          width: 110,
          child: StudioField(
            controller: _c,
            hint: '7331',
            mono: true,
            dense: true,
            onSubmitted: (v) {
              final port = int.tryParse(v);
              if (port != null && port > 0 && port < 65536) {
                widget.onSubmit(port);
              }
            },
          ),
        ),
      ],
    );
  }
}

/// Shortcut reference, mirroring the React settings Shortcuts tab.
class _ShortcutsSection extends StatelessWidget {
  const _ShortcutsSection();

  static const _shortcuts = [
    ('Open command palette', 'Ctrl K  ·  Ctrl P'),
    ('Quick theme switcher', 'Ctrl K, Ctrl T'),
    ('New request tab', 'Ctrl T'),
    ('Close tab', 'Ctrl W'),
    ('Send request', 'Ctrl Enter'),
    ('Save request', 'Ctrl S'),
    ('Toggle history', 'Ctrl H'),
    ('Toggle sidebar', 'Ctrl B'),
    ('Open settings', 'Ctrl ,'),
    ('Close modal / palette', 'Esc'),
  ];

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return _SettingsCard(
      title: 'Keyboard shortcuts',
      description: 'Global shortcuts available in the main window.',
      children: [
        for (final (action, keys) in _shortcuts)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    action,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: t.bg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: t.borderMuted),
                  ),
                  child: Text(
                    keys,
                    style: t.monoStyle.copyWith(
                      fontSize: 10.5,
                      color: t.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  static const String repoUrl = 'https://github.com/Veyak/veyak';

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SettingsCard(
          title: 'Veyak',
          description:
              'Blazing-fast, native, offline-first multi-protocol API studio. '
              'HTTP, WebSocket, GraphQL and gRPC — built with Flutter & Rust.',
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/icon.png',
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Veyak',
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Version ${UpdateStore.currentVersion}',
                      style: TextStyle(color: t.textMuted, fontSize: 11.5),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        _SettingsCard(
          title: 'Developer',
          children: [
            Text(
              'Hrithik Dhakrey',
              style: TextStyle(
                color: t.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        _SettingsCard(
          title: 'Contribute',
          description:
              'Veyak is open source — report issues, suggest features or send pull requests on GitHub.',
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: StudioButton(
                label: 'Open GitHub repository',
                icon: CupertinoIcons.link,
                kind: StudioButtonKind.primary,
                compact: true,
                onPressed: () => launchUrl(
                  Uri.parse(repoUrl),
                  mode: LaunchMode.externalApplication,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _FontDropdown extends StatelessWidget {
  final String label;
  final List<String> fonts;
  final String value;
  final ValueChanged<String> onChanged;

  const _FontDropdown({
    required this.label,
    required this.fonts,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
        const SizedBox(height: 5),
        Builder(
          builder: (ctx) => GestureDetector(
            onTap: () => showStudioMenu(ctx, [
              for (final f in fonts)
                StudioMenuItem(
                  label: f,
                  icon: f == value
                      ? CupertinoIcons.checkmark
                      : CupertinoIcons.circle,
                  onTap: () => onChanged(f),
                ),
            ], width: 260),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.borderMuted),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.monoStyle
                          .copyWith(fontSize: 12, color: t.textPrimary),
                    ),
                  ),
                  Icon(CupertinoIcons.chevron_down,
                      size: 9, color: t.textMuted),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Footer
// ---------------------------------------------------------------------------

class _Footer extends StatelessWidget {
  final SettingsStore store;
  final bool savedFlash;
  final VoidCallback? onSave;

  const _Footer({
    required this.store,
    required this.savedFlash,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (store.error != null)
            Expanded(
              child: Text(
                store.error!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.error, fontSize: 11.5),
              ),
            )
          else if (savedFlash)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(CupertinoIcons.checkmark_circle_fill,
                    size: 13, color: t.success),
                const SizedBox(width: 6),
                Text(
                  'Settings saved',
                  style: TextStyle(color: t.success, fontSize: 11.5),
                ),
              ],
            )
          else
            const Spacer(),
          StudioButton(
            label: 'Done',
            kind: StudioButtonKind.ghost,
            compact: true,
            onPressed: () => store.closeSettings(),
          ),
          const SizedBox(width: 8),
          StudioButton(
            label: 'Save changes',
            kind: StudioButtonKind.primary,
            compact: true,
            busy: store.isLoading,
            onPressed: onSave,
          ),
        ],
      ),
    );
  }
}
