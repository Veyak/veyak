import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';
import 'auth_editor.dart';
import 'code_editor.dart';
import 'key_value_table.dart';

enum _RestSection { params, headers, body, auth, cookies, scripts }

/// Fresh Studio REST request panel.
class RestRequestPanel extends StatefulWidget {
  final ApiRequest request;
  const RestRequestPanel({super.key, required this.request});

  @override
  State<RestRequestPanel> createState() => _RestRequestPanelState();
}

class _RestRequestPanelState extends State<RestRequestPanel> {
  _RestSection _section = _RestSection.params;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();
    final req = widget.request;

    void update(ApiRequest Function(ApiRequest) fn) {
      varta.updateActiveRequest(
        (current) => RequestItem.http(fn((current as RequestItem_Http).field0)),
      );
    }

    return Container(
      decoration: BoxDecoration(color: t.panel),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: StudioUnderlineTabs<_RestSection>(
              options: [
                (_RestSection.params, 'Params'),
                (_RestSection.headers, 'Headers'),
                (_RestSection.body, 'Body'),
                (_RestSection.auth, 'Auth'),
                (_RestSection.cookies, 'Cookies'),
                (_RestSection.scripts, 'Scripts'),
              ],
              selected: _section,
              onSelect: (s) => setState(() => _section = s),
            ),
          ),
          Container(height: 1, color: t.borderMuted),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: switch (_section) {
                _RestSection.params => KeyValueEditor(
                    rows: req.params,
                    keyHint: 'param',
                    valueHint: 'value',
                    onChanged: (rows) =>
                        update((r) => copyApiRequest(r, params: rows)),
                  ),
                _RestSection.headers => KeyValueEditor(
                    rows: req.headers,
                    keyHint: 'header',
                    valueHint: 'value',
                    onChanged: (rows) =>
                        update((r) => copyApiRequest(r, headers: rows)),
                  ),
                _RestSection.body => _BodyEditor(
                    body: req.body,
                    onChanged: (b) =>
                        update((r) => copyApiRequest(r, body: b)),
                  ),
                _RestSection.auth => AuthEditor(
                    auth: req.auth,
                    onChanged: (a) =>
                        update((r) => copyApiRequest(r, auth: a)),
                  ),
                _RestSection.cookies => _CookiesEditor(
                    cookies: req.cookies,
                    onChanged: (c) =>
                        update((r) => copyApiRequest(r, cookies: c)),
                  ),
                _RestSection.scripts => _ScriptsEditor(
                    request: req,
                    onChanged: update,
                  ),
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BodyEditor extends StatelessWidget {
  final RequestBody body;
  final ValueChanged<RequestBody> onChanged;
  const _BodyEditor({required this.body, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final mode = body.mode;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            StudioChip(
              label: 'None',
              selected: mode == null,
              onTap: () => onChanged(copyRequestBody(body, clearMode: true)),
            ),
            for (final m in BodyMode.values)
              StudioChip(
                label: bodyModeLabel(m),
                selected: mode == m,
                onTap: () => onChanged(copyRequestBody(body, mode: m)),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (mode == null)
          Text(
            'This request has no body.',
            style: TextStyle(color: t.textMuted, fontSize: 12),
          )
        else if (mode == BodyMode.formData)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeyValueEditor(
                rows: body.formData ?? const [],
                keyHint: 'field',
                valueHint: 'value',
                onChanged: (rows) =>
                    onChanged(copyRequestBody(body, formData: rows)),
              ),
              const SizedBox(height: 12),
              _FileListEditor(
                files: body.files ?? const [],
                onChanged: (files) =>
                    onChanged(copyRequestBody(body, files: files)),
              ),
            ],
          )
        else if (mode == BodyMode.urlencoded)
          KeyValueEditor(
            rows: body.urlEncoded ?? const [],
            keyHint: 'field',
            valueHint: 'value',
            onChanged: (rows) =>
                onChanged(copyRequestBody(body, urlEncoded: rows)),
          )
        else
          CodeEditor(
            key: ValueKey('body_${mode.name}'),
            initialText: body.raw ?? '',
            language: mode == BodyMode.json
                ? CodeLanguage.json
                : CodeLanguage.plain,
            minHeight: 220,
            hint: mode == BodyMode.json ? '{\n  "key": "value"\n}' : 'Body…',
            onChanged: (v) => onChanged(copyRequestBody(body, raw: v)),
          ),
      ],
    );
  }
}

class _FileListEditor extends StatelessWidget {
  final List<UploadedFile> files;
  final ValueChanged<List<UploadedFile>> onChanged;
  const _FileListEditor({required this.files, required this.onChanged});

  Future<void> _pick() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null) return;
    final added = [
      for (final f in result.files)
        if (f.path != null)
          UploadedFile(
            id: newLocalId('file'),
            name: f.name,
            sizeBytes: BigInt.from(f.size),
            path: f.path!,
          ),
    ];
    if (added.isNotEmpty) onChanged([...files, ...added]);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('FILES',
                  style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
            ),
            StudioIconButton(
              icon: CupertinoIcons.paperclip,
              tooltip: 'Attach file',
              size: 24,
              onTap: _pick,
            ),
          ],
        ),
        if (files.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Attach files for multipart upload.',
              style: TextStyle(color: t.textMuted, fontSize: 11.5),
            ),
          )
        else
          for (final f in files)
            Container(
              margin: const EdgeInsets.only(top: 5),
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: t.bg,
                borderRadius: BorderRadius.circular(t.radiusMd),
                border: Border.all(color: t.borderMuted),
              ),
              child: Row(
                children: [
                  Icon(CupertinoIcons.doc, size: 13, color: t.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    formatBytes(f.sizeBytes.toInt()),
                    style:
                        TextStyle(color: t.textMuted, fontSize: 10.5),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.xmark,
                    size: 24,
                    onTap: () => onChanged(
                      files.where((x) => x.id != f.id).toList(),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _CookiesEditor extends StatelessWidget {
  final List<CookieRow> cookies;
  final ValueChanged<List<CookieRow>> onChanged;
  const _CookiesEditor({required this.cookies, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < cookies.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _CookieTile(
              key: ValueKey(cookies[i].id),
              cookie: cookies[i],
              onChanged: (c) {
                final next = [...cookies];
                next[i] = c;
                onChanged(next);
              },
              onRemove: () {
                final next = [...cookies]..removeAt(i);
                onChanged(next);
              },
            ),
          ),
        StudioButton(
          label: 'Add cookie',
          icon: CupertinoIcons.add,
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: () => onChanged([
            ...cookies,
            CookieRow(
              id: newLocalId('cookie'),
              name: '',
              value: '',
              domain: '',
            ),
          ]),
        ),
        if (cookies.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Cookies are sent with the request via the Cookie header.',
              style: TextStyle(color: t.textMuted, fontSize: 11.5),
            ),
          ),
      ],
    );
  }
}

class _CookieTile extends StatefulWidget {
  final CookieRow cookie;
  final ValueChanged<CookieRow> onChanged;
  final VoidCallback onRemove;
  const _CookieTile({
    super.key,
    required this.cookie,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_CookieTile> createState() => _CookieTileState();
}

class _CookieTileState extends State<_CookieTile> {
  late final TextEditingController _name =
      TextEditingController(text: widget.cookie.name);
  late final TextEditingController _value =
      TextEditingController(text: widget.cookie.value);
  late final TextEditingController _domain =
      TextEditingController(text: widget.cookie.domain);

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _domain.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(CookieRow(
        id: widget.cookie.id,
        name: _name.text,
        value: _value.text,
        domain: _domain.text,
      ));

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Row(
        children: [
          Expanded(
            child: StudioField(
              controller: _name,
              hint: 'name',
              dense: true,
              mono: true,
              onChanged: (_) => _emit(),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: StudioField(
              controller: _value,
              hint: 'value',
              dense: true,
              mono: true,
              onChanged: (_) => _emit(),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: StudioField(
              controller: _domain,
              hint: 'domain',
              dense: true,
              mono: true,
              onChanged: (_) => _emit(),
            ),
          ),
          StudioIconButton(
            icon: CupertinoIcons.trash,
            size: 26,
            color: t.error,
            onTap: widget.onRemove,
          ),
        ],
      ),
    );
  }
}

class _ScriptsEditor extends StatelessWidget {
  final ApiRequest request;
  final void Function(ApiRequest Function(ApiRequest)) onChanged;
  const _ScriptsEditor({required this.request, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScriptBlock(
          title: 'Pre-request script',
          script: request.preRequestScript ?? '',
          language: request.preRequestLanguage ?? ScriptLanguage.javascript,
          onScript: (v) => onChanged(
            (r) => copyApiRequest(r, preRequestScript: v),
          ),
          onLanguage: (l) => onChanged(
            (r) => copyApiRequest(r, preRequestLanguage: l),
          ),
        ),
        const SizedBox(height: 16),
        _ScriptBlock(
          title: 'Post-response script',
          script: request.postRequestScript ?? '',
          language: request.postRequestLanguage ?? ScriptLanguage.javascript,
          onScript: (v) => onChanged(
            (r) => copyApiRequest(r, postRequestScript: v),
          ),
          onLanguage: (l) => onChanged(
            (r) => copyApiRequest(r, postRequestLanguage: l),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Scripts run around the request. Use tests in the post-response '
          'script to assert on status, body and timing.',
          style: TextStyle(color: t.textMuted, fontSize: 11.5),
        ),
      ],
    );
  }
}

class _ScriptBlock extends StatelessWidget {
  final String title;
  final String script;
  final ScriptLanguage language;
  final ValueChanged<String> onScript;
  final ValueChanged<ScriptLanguage> onLanguage;

  const _ScriptBlock({
    required this.title,
    required this.script,
    required this.language,
    required this.onScript,
    required this.onLanguage,
  });

  @override
  Widget build(BuildContext context) {
    final lang = switch (language) {
      ScriptLanguage.javascript => CodeLanguage.javascript,
      ScriptLanguage.python => CodeLanguage.python,
      ScriptLanguage.go => CodeLanguage.go,
      ScriptLanguage.rust => CodeLanguage.rust,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title.toUpperCase(),
                  style: context.studio.sectionLabelStyle),
            ),
            Builder(
              builder: (ctx) => GestureDetector(
                onTap: () => showStudioMenu(ctx, [
                  for (final l in ScriptLanguage.values)
                    StudioMenuItem(
                      label: scriptLanguageLabel(l),
                      icon: l == language
                          ? CupertinoIcons.checkmark
                          : CupertinoIcons.circle,
                      onTap: () => onLanguage(l),
                    ),
                ]),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      scriptLanguageLabel(language),
                      style: TextStyle(
                        color: context.studio.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(CupertinoIcons.chevron_down,
                        size: 9, color: context.studio.textMuted),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        CodeEditor(
          key: ValueKey('${title}_${language.name}'),
          initialText: script,
          language: lang,
          minHeight: 120,
          hint: '// script…',
          onChanged: onScript,
        ),
      ],
    );
  }
}
