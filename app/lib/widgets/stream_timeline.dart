import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/syntax_highlighter.dart';

enum _DirectionFilter { all, sent, received }

/// Shared streaming-message timeline with a filter toolbar: direction pills,
/// errors-only toggle, text search and auto-scroll — used by the WebSocket,
/// gRPC and GraphQL-subscription views.
class StreamTimeline extends StatefulWidget {
  final List<StreamMessageItem> messages;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptySubtitle;

  const StreamTimeline({
    super.key,
    required this.messages,
    this.emptyIcon = CupertinoIcons.bolt_horizontal,
    this.emptyTitle = 'No messages yet',
    this.emptySubtitle,
  });

  @override
  State<StreamTimeline> createState() => _StreamTimelineState();
}

class _StreamTimelineState extends State<StreamTimeline> {
  _DirectionFilter _direction = _DirectionFilter.all;
  bool _errorsOnly = false;
  bool _autoScroll = true;
  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<StreamMessageItem> get _filtered {
    final q = _search.text.trim().toLowerCase();
    return widget.messages.where((m) {
      if (_errorsOnly && !m.isError) return false;
      if (_direction == _DirectionFilter.sent && m.direction != 'sent') {
        return false;
      }
      if (_direction == _DirectionFilter.received && m.direction == 'sent') {
        return false;
      }
      if (q.isNotEmpty && !m.data.toLowerCase().contains(q)) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final filtered = _filtered;

    if (_autoScroll && filtered.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter toolbar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              StudioSegmented<_DirectionFilter>(
                options: const [
                  (_DirectionFilter.all, 'All'),
                  (_DirectionFilter.sent, 'Sent'),
                  (_DirectionFilter.received, 'Received'),
                ],
                selected: _direction,
                onSelect: (d) => setState(() => _direction = d),
              ),
              const SizedBox(width: 8),
              StudioChip(
                label: 'Errors',
                color: t.error,
                selected: _errorsOnly,
                onTap: () => setState(() => _errorsOnly = !_errorsOnly),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StudioField(
                  controller: _search,
                  hint: 'Filter messages…',
                  dense: true,
                  mono: true,
                ),
              ),
              const SizedBox(width: 8),
              StudioIconButton(
                icon: _autoScroll
                    ? CupertinoIcons.arrow_down_to_line
                    : CupertinoIcons.arrow_down_to_line_alt,
                tooltip: _autoScroll
                    ? 'Auto-scroll on'
                    : 'Auto-scroll off',
                active: _autoScroll,
                onTap: () => setState(() => _autoScroll = !_autoScroll),
              ),
            ],
          ),
        ),
        Container(height: 1, color: t.borderMuted),
        Expanded(
          child: filtered.isEmpty
              ? StudioPlaceholder(
                  icon: widget.emptyIcon,
                  title: widget.messages.isEmpty
                      ? widget.emptyTitle
                      : 'No messages match the filters',
                  subtitle: widget.messages.isEmpty
                      ? widget.emptySubtitle
                      : null,
                )
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) =>
                      StreamMessageTile(message: filtered[i]),
                ),
        ),
      ],
    );
  }
}

/// A single streaming message bubble (sent = right/accent, received = left).
class StreamMessageTile extends StatelessWidget {
  final StreamMessageItem message;
  const StreamMessageTile({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final sent = message.direction == 'sent';
    final system = message.direction == 'closed' ||
        message.direction == 'connecting' ||
        message.direction == 'complete';
    final color = message.isError
        ? t.error
        : system
            ? t.textMuted
            : sent
                ? t.secondary
                : t.success;

    return Align(
      alignment: sent ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(10),
        constraints: const BoxConstraints(maxWidth: 640),
        decoration: BoxDecoration(
          color: system ? t.panelRaised : t.bg,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(color: color.withAlpha(70)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  message.direction.toUpperCase(),
                  style: TextStyle(
                    color: color,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                if (message.latencyMs != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${message.latencyMs} ms',
                    style: TextStyle(color: t.textMuted, fontSize: 10),
                  ),
                ],
                const SizedBox(width: 8),
                Text(
                  formatTimestampHms(message.timestamp),
                  style: TextStyle(color: t.textMuted, fontSize: 10),
                ),
              ],
            ),
            if (message.data.isNotEmpty) ...[
              const SizedBox(height: 5),
              StudioSelectableText.rich(
                SyntaxHighlighter.highlight(
                  message.data,
                  CodeLanguage.json,
                  t,
                  baseStyle: t.monoStyle.copyWith(fontSize: 11.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
