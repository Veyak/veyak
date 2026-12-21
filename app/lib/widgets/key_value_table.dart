import '../bridge/models.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Editor for `List<KeyValueRow>` — params, headers, metadata, env vars.
/// A trailing ghost row appends a new row as soon as it is typed into.
class KeyValueEditor extends StatelessWidget {
  final List<KeyValueRow> rows;
  final ValueChanged<List<KeyValueRow>> onChanged;
  final String keyHint;
  final String valueHint;
  final bool showToggle;

  const KeyValueEditor({
    super.key,
    required this.rows,
    required this.onChanged,
    this.keyHint = 'Key',
    this.valueHint = 'Value',
    this.showToggle = true,
  });

  void _update(int index, {String? key, String? value, bool? enabled}) {
    final next = [...rows];
    final row = next[index];
    next[index] = KeyValueRow(
      id: row.id,
      key: key ?? row.key,
      value: value ?? row.value,
      enabled: enabled ?? row.enabled,
    );
    onChanged(next);
  }

  void _remove(int index) {
    final next = [...rows]..removeAt(index);
    onChanged(next);
  }

  void _add({String key = '', String value = ''}) {
    onChanged([
      ...rows,
      KeyValueRow(id: newLocalId('kv'), key: key, value: value, enabled: true),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: t.bg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(t.radiusMd)),
            border: Border.all(color: t.borderMuted),
          ),
          child: Row(
            children: [
              if (showToggle) const SizedBox(width: 34),
              Expanded(
                child: Text('KEY',
                    style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('VALUE',
                    style: t.sectionLabelStyle.copyWith(fontSize: 9.5)),
              ),
              const SizedBox(width: 30),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: t.borderMuted),
              right: BorderSide(color: t.borderMuted),
              bottom: BorderSide(color: t.borderMuted),
            ),
            borderRadius:
                BorderRadius.vertical(bottom: Radius.circular(t.radiusMd)),
          ),
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++)
                _KvRow(
                  key: ValueKey(rows[i].id),
                  row: rows[i],
                  showToggle: showToggle,
                  onChanged: ({k, v, e}) =>
                      _update(i, key: k, value: v, enabled: e),
                  onRemove: () => _remove(i),
                ),
              _GhostRow(
                keyHint: keyHint,
                valueHint: valueHint,
                onCommit: (k, v) => _add(key: k, value: v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _KvRow extends StatefulWidget {
  final KeyValueRow row;
  final bool showToggle;
  final void Function({String? k, String? v, bool? e}) onChanged;
  final VoidCallback onRemove;

  const _KvRow({
    super.key,
    required this.row,
    required this.showToggle,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_KvRow> createState() => _KvRowState();
}

class _KvRowState extends State<_KvRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final row = widget.row;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: t.borderMuted)),
          color: _hover ? t.panelRaised.withAlpha(120) : null,
        ),
        child: Row(
          children: [
            if (widget.showToggle)
              SizedBox(
                width: 34,
                child: Center(
                  child: StudioToggle(
                    value: row.enabled,
                    onChanged: (v) => widget.onChanged(e: v),
                  ),
                ),
              ),
            Expanded(
              child: _InlineCell(
                initial: row.key,
                hint: 'key',
                enabled: row.enabled,
                onChanged: (v) => widget.onChanged(k: v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _InlineCell(
                initial: row.value,
                hint: 'value',
                enabled: row.enabled,
                onChanged: (v) => widget.onChanged(v: v),
              ),
            ),
            SizedBox(
              width: 30,
              child: _hover
                  ? StudioIconButton(
                      icon: CupertinoIcons.trash,
                      size: 24,
                      color: t.error,
                      onTap: widget.onRemove,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _GhostRow extends StatelessWidget {
  final String keyHint;
  final String valueHint;
  final void Function(String key, String value) onCommit;

  const _GhostRow({
    required this.keyHint,
    required this.valueHint,
    required this.onCommit,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    String key = '';
    String value = '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.borderMuted)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 34),
          Expanded(
            child: _InlineCell(
              initial: '',
              hint: keyHint,
              ghost: true,
              onChanged: (v) {
                key = v;
                if (v.isNotEmpty) onCommit(v, value);
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _InlineCell(
              initial: '',
              hint: valueHint,
              ghost: true,
              onChanged: (v) {
                value = v;
                if (key.isNotEmpty || v.isNotEmpty) onCommit(key, v);
              },
            ),
          ),
          const SizedBox(width: 30),
        ],
      ),
    );
  }
}

/// Borderless inline text cell that syncs external changes when unfocused.
class _InlineCell extends StatefulWidget {
  final String initial;
  final String hint;
  final bool enabled;
  final bool ghost;
  final ValueChanged<String> onChanged;

  const _InlineCell({
    required this.initial,
    required this.hint,
    required this.onChanged,
    this.enabled = true,
    this.ghost = false,
  });

  @override
  State<_InlineCell> createState() => _InlineCellState();
}

class _InlineCellState extends State<_InlineCell> {
  late final TextEditingController _c =
      TextEditingController(text: widget.initial);
  final FocusNode _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus && _c.text != widget.initial) {
        _c.text = widget.initial;
      }
    });
  }

  @override
  void didUpdateWidget(_InlineCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_f.hasFocus && _c.text != widget.initial) {
      // Deferred: didUpdateWidget runs during build; controller mutations
      // notify listeners and must not happen in that phase.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _f.hasFocus || _c.text == widget.initial) return;
        _c.value = TextEditingValue(
          text: widget.initial,
          selection: TextSelection.collapsed(offset: widget.initial.length),
        );
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final style = t.monoStyle.copyWith(
      fontSize: 12,
      color: widget.enabled
          ? (widget.ghost ? t.textMuted : t.textPrimary)
          : t.textMuted,
    );
    return Stack(
      children: [
        EditableText(
          controller: _c,
          focusNode: _f,
          style: style,
          cursorColor: t.primary,
          backgroundCursorColor: t.textMuted,
          selectionColor: t.primary.withAlpha(70),
          maxLines: 1,
          onChanged: widget.onChanged,
        ),
        if (_c.text.isEmpty)
          IgnorePointer(
            child: Text(widget.hint, style: style.copyWith(color: t.textMuted)),
          ),
      ],
    );
  }
}
