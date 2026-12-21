import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';
import 'stream_timeline.dart';

enum _RespSection { body, headers, cookies, tests, console, history }

/// Fresh Studio response panel — status banner plus sectioned details for
/// REST, GraphQL and gRPC tabs.
class StudioResponsePanel extends StatefulWidget {
  final RequestTabState tab;
  const StudioResponsePanel({super.key, required this.tab});

  @override
  State<StudioResponsePanel> createState() => _StudioResponsePanelState();
}

class _StudioResponsePanelState extends State<StudioResponsePanel> {
  _RespSection _section = _RespSection.body;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.watch<VartaStore>();
    final tab = widget.tab;
    final proto = protocolOf(tab.request);

    final resp = tab.response;
    final gqlResp = tab.graphqlResponse;
    final hasGrpc = proto == RequestProtocol.grpc &&
        (tab.grpcResponseStatus != null || tab.grpcMessages.isNotEmpty);
    final busy = tab.isSending ||
        tab.graphqlCallStatus == GraphQlCallStatus.sending ||
        tab.grpcCallStatus == GrpcCallStatus.invoking;

    final hasAny =
        resp != null || gqlResp != null || hasGrpc || tab.error != null;

    return Container(
      decoration: BoxDecoration(color: t.panel),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StatusBanner(tab: tab, proto: proto, busy: busy),
          Container(height: 1, color: t.borderMuted),
          if (!hasAny)
            Expanded(
              child: busy
                  ? const Center(child: StudioSpinner(size: 22))
                  : const StudioPlaceholder(
                      icon: CupertinoIcons.paperplane,
                      title: 'No response yet',
                      subtitle: 'Send the request to see the response here.',
                    ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: StudioUnderlineTabs<_RespSection>(
                options: [
                  (_RespSection.body, 'Body'),
                  (_RespSection.headers, 'Headers'),
                  if (proto == RequestProtocol.rest)
                    (_RespSection.cookies, 'Cookies'),
                  if (resp?.testResults != null)
                    (_RespSection.tests, 'Tests'),
                  if (resp?.consoleOutput != null)
                    (_RespSection.console, 'Console'),
                  (_RespSection.history, 'History'),
                ],
                selected: _section,
                onSelect: (s) => setState(() => _section = s),
              ),
            ),
            Container(height: 1, color: t.borderMuted),
            Expanded(child: _sectionBody(context, tab, proto, varta)),
          ],
        ],
      ),
    );
  }

  Widget _sectionBody(BuildContext context, RequestTabState tab,
      RequestProtocol proto, VartaStore varta) {
    final resp = tab.response;
    final gql = tab.graphqlResponse;

    if (tab.error != null && _section == _RespSection.body) {
      return _ErrorView(message: tab.error!);
    }

    switch (_section) {
      case _RespSection.body:
        if (proto == RequestProtocol.grpc) {
          return StreamTimeline(
            messages: tab.grpcMessages,
            emptyIcon: CupertinoIcons.arrow_left_right,
            emptyTitle: 'No messages',
          );
        }
        if (proto == RequestProtocol.graphql &&
            tab.graphqlSubscriptionMessages.isNotEmpty) {
          return StreamTimeline(
            messages: tab.graphqlSubscriptionMessages,
            emptyIcon: CupertinoIcons.hexagon,
            emptyTitle: 'No subscription events',
          );
        }
        final body = gql != null
            ? (gql.data ?? gql.errors ?? '')
            : (resp?.body ?? '');
        return _BodyView(body: body);
      case _RespSection.headers:
        final headers = gql?.headers ?? resp?.headers ?? const [];
        return _HeadersView(headers: headers);
      case _RespSection.cookies:
        return _CookiesView(cookies: resp?.cookies ?? const []);
      case _RespSection.tests:
        return _TestsView(results: resp?.testResults ?? const []);
      case _RespSection.console:
        return _ConsoleView(lines: resp?.consoleOutput ?? const []);
      case _RespSection.history:
        final reqId = requestId(tab.request);
        final entries = varta.requestHistoryCache[reqId] ?? const [];
        if (entries.isEmpty) {
          return const StudioPlaceholder(
            icon: CupertinoIcons.clock,
            title: 'No runs yet',
            subtitle: 'Previous responses for this request appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(10),
          children: [
            for (final e in entries)
              _HistoryRunTile(
                entry: e,
                selected: tab.activeHistoryEntry?.id == e.id,
                onTap: () => varta.selectHistoryEntry(
                    tab.activeHistoryEntry?.id == e.id ? null : e),
              ),
          ],
        );
    }
  }
}

class _StatusBanner extends StatelessWidget {
  final RequestTabState tab;
  final RequestProtocol proto;
  final bool busy;
  const _StatusBanner({
    required this.tab,
    required this.proto,
    required this.busy,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;

    int? status;
    String? statusText;
    int? timeMs;
    int? sizeBytes;

    final resp = tab.response;
    final gql = tab.graphqlResponse;
    if (proto == RequestProtocol.graphql && gql != null) {
      status = gql.status;
      statusText = gql.statusText;
      timeMs = gql.timeMs.toInt();
      sizeBytes = gql.sizeBytes.toInt();
    } else if (proto == RequestProtocol.grpc &&
        tab.grpcResponseStatus != null) {
      status = tab.grpcResponseStatus!.code;
      statusText = tab.grpcResponseStatus!.text;
      timeMs = tab.grpcLastLatencyMs;
    } else if (resp != null) {
      status = resp.status;
      statusText = resp.statusText;
      timeMs = resp.timeMs.toInt();
      sizeBytes = resp.sizeBytes.toInt();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Row(
        children: [
          Text('RESPONSE', style: t.sectionLabelStyle),
          const SizedBox(width: 10),
          if (busy) const StudioSpinner(size: 13),
          if (status != null) ...[
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: t.statusColor(status).withAlpha(28),
                borderRadius: BorderRadius.circular(6),
                border:
                    Border.all(color: t.statusColor(status).withAlpha(110)),
              ),
              child: Text(
                '$status ${statusText ?? ''}'.trim(),
                style: TextStyle(
                  color: t.statusColor(status),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 10),
            if (timeMs != null)
              Text(
                formatDuration(timeMs),
                style: TextStyle(color: t.textSecondary, fontSize: 11.5),
              ),
            if (sizeBytes != null) ...[
              const SizedBox(width: 8),
              Text(
                formatBytes(sizeBytes),
                style: TextStyle(color: t.textSecondary, fontSize: 11.5),
              ),
            ],
          ],
          if (tab.error != null && status == null) ...[
            Icon(CupertinoIcons.exclamationmark_triangle_fill,
                size: 12, color: t.error),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tab.error!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: t.error, fontSize: 11.5),
              ),
            ),
          ] else
            const Spacer(),
          if (_downloadableBody != null)
            StudioIconButton(
              icon: CupertinoIcons.square_arrow_down,
              tooltip: 'Download response body',
              size: 26,
              onTap: () => _download(context),
            ),
        ],
      ),
    );
  }

  String? get _downloadableBody {
    final gql = tab.graphqlResponse;
    if (proto == RequestProtocol.graphql && gql != null) {
      final body = gql.data ?? gql.errors ?? '';
      return body.isEmpty ? null : body;
    }
    final body = tab.response?.body ?? '';
    return body.isEmpty ? null : body;
  }

  Future<void> _download(BuildContext context) async {
    final body = _downloadableBody;
    if (body == null) return;
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save response body',
      fileName: 'response.json',
    );
    if (path == null) return;
    await File(path).writeAsString(body);
  }
}

class _BodyView extends StatefulWidget {
  final String body;
  const _BodyView({required this.body});

  @override
  State<_BodyView> createState() => _BodyViewState();
}

class _BodyViewState extends State<_BodyView> {
  bool _pretty = true;
  bool _wrap = true;
  bool _copied = false;

  String _format(String raw) {
    if (!_pretty) return raw;
    final trimmed = raw.trimLeft();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      try {
        return const JsonEncoder.withIndent('  ')
            .convert(jsonDecode(raw));
      } catch (_) {
        return raw;
      }
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (widget.body.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.doc,
        title: 'Empty body',
      );
    }
    final formatted = _format(widget.body);
    final trimmed = formatted.trimLeft();
    final lang = trimmed.startsWith('{') || trimmed.startsWith('[')
        ? CodeLanguage.json
        : trimmed.startsWith('<')
            ? CodeLanguage.xml
            : CodeLanguage.plain;
    final isJson = lang == CodeLanguage.json;

    final content = Container(
      width: _wrap ? double.infinity : null,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: StudioSelectableText.rich(
        SyntaxHighlighter.highlight(formatted, lang, t),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Toolbar: pretty/raw, wrap, copy
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              if (isJson)
                StudioSegmented<bool>(
                  options: const [(true, 'Pretty'), (false, 'Raw')],
                  selected: _pretty,
                  onSelect: (v) => setState(() => _pretty = v),
                ),
              const SizedBox(width: 8),
              StudioChip(
                label: 'Wrap',
                selected: _wrap,
                onTap: () => setState(() => _wrap = !_wrap),
              ),
              const Spacer(),
              StudioIconButton(
                icon: _copied
                    ? CupertinoIcons.checkmark
                    : CupertinoIcons.doc_on_clipboard,
                tooltip: _copied ? 'Copied!' : 'Copy body',
                color: _copied ? t.success : null,
                size: 26,
                onTap: () async {
                  await Clipboard.setData(ClipboardData(text: formatted));
                  setState(() => _copied = true);
                  Future.delayed(const Duration(seconds: 2), () {
                    if (mounted) setState(() => _copied = false);
                  });
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: _wrap
                ? content
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: content,
                  ),
          ),
        ),
      ],
    );
  }
}

class _HeadersView extends StatelessWidget {
  final List<(String, String)> headers;
  const _HeadersView({required this.headers});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (headers.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.list_bullet,
        title: 'No headers',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final (name, value) in headers)
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: t.borderMuted)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 200,
                  child: StudioSelectableText(
                    name,
                    style: t.monoStyle.copyWith(
                      fontSize: 11.5,
                      color: t.syntaxProperty,
                    ),
                  ),
                ),
                Expanded(
                  child: StudioSelectableText(
                    value,
                    style: t.monoStyle
                        .copyWith(fontSize: 11.5, color: t.textPrimary),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CookiesView extends StatelessWidget {
  final List<CookieRow> cookies;
  const _CookiesView({required this.cookies});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (cookies.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.circle_grid_hex,
        title: 'No cookies',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final c in cookies)
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(color: t.borderMuted),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.name,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                StudioSelectableText(
                  c.value,
                  style: t.monoStyle
                      .copyWith(fontSize: 11.5, color: t.textSecondary),
                ),
                if (c.domain.isNotEmpty)
                  Text(
                    c.domain,
                    style: TextStyle(color: t.textMuted, fontSize: 10.5),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TestsView extends StatelessWidget {
  final List<ScriptTestResult> results;
  const _TestsView({required this.results});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (results.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.checkmark_shield,
        title: 'No test results',
      );
    }
    final passed = results.where((r) => r.passed).length;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          '$passed / ${results.length} passed',
          style: TextStyle(
            color: passed == results.length ? t.success : t.warning,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        for (final r in results)
          Container(
            margin: const EdgeInsets.only(bottom: 5),
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: t.bg,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(
                color: (r.passed ? t.success : t.error).withAlpha(70),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  r.passed
                      ? CupertinoIcons.checkmark_circle_fill
                      : CupertinoIcons.xmark_circle_fill,
                  size: 14,
                  color: r.passed ? t.success : t.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name,
                        style: TextStyle(
                          color: t.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (r.error != null)
                        Text(
                          r.error!,
                          style:
                              TextStyle(color: t.error, fontSize: 11),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ConsoleView extends StatelessWidget {
  final List<String> lines;
  const _ConsoleView({required this.lines});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (lines.isEmpty) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.text_alignleft,
        title: 'No console output',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: StudioSelectableText(
              line,
              style: t.monoStyle
                  .copyWith(fontSize: 11.5, color: t.textSecondary),
            ),
          ),
      ],
    );
  }
}

class _HistoryRunTile extends StatelessWidget {
  final HistoryEntry entry;
  final bool selected;
  final VoidCallback onTap;
  const _HistoryRunTile({
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? t.primary.withAlpha(22) : t.bg,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(
            color: selected ? t.primary.withAlpha(120) : t.borderMuted,
          ),
        ),
        child: Row(
          children: [
            Text(
              '${entry.status}',
              style: TextStyle(
                color: t.statusColor(entry.status),
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              formatDuration(entry.durationMs.toInt()),
              style: TextStyle(color: t.textSecondary, fontSize: 11.5),
            ),
            const Spacer(),
            Text(
              formatTimestampHms(entry.createdAt),
              style: TextStyle(color: t.textMuted, fontSize: 10.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  const _ErrorView({required this.message});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(CupertinoIcons.exclamationmark_triangle_fill,
                size: 26, color: t.error),
            const SizedBox(height: 10),
            StudioSelectableText(
              message,
              style: TextStyle(color: t.error, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
