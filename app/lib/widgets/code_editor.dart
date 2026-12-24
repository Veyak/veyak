import 'dart:math' as math;

import '../ui/studio_ui.dart';
import '../utils/syntax_highlighter.dart';

/// Multiline code editor with syntax highlighting and a line-number gutter,
/// styled by Studio tokens.
///
/// Owns its [SyntaxTextEditingController]; give it a [key] that changes when
/// the edited document identity changes (e.g. body mode, script language).
class CodeEditor extends StatefulWidget {
  final String initialText;
  final CodeLanguage language;
  final ValueChanged<String>? onChanged;
  final String? hint;
  final double minHeight;
  final bool expands;
  final bool highlightEnvOnly;
  final bool showLineNumbers;

  const CodeEditor({
    super.key,
    this.initialText = '',
    this.language = CodeLanguage.plain,
    this.onChanged,
    this.hint,
    this.minHeight = 120,
    this.expands = false,
    this.highlightEnvOnly = false,
    this.showLineNumbers = true,
  });

  @override
  State<CodeEditor> createState() => CodeEditorState();
}

class CodeEditorState extends State<CodeEditor> {
  late final SyntaxTextEditingController _controller =
      SyntaxTextEditingController(
    text: widget.initialText,
    language: widget.language,
    highlightEnvOnly: widget.highlightEnvOnly,
  );
  final FocusNode _focusNode = FocusNode();
  final ScrollController _editorScroll = ScrollController();
  final ScrollController _gutterScroll = ScrollController();

  String get text => _controller.text;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() => setState(() {}));
    _editorScroll.addListener(_syncGutter);
  }

  void _syncGutter() {
    if (!_gutterScroll.hasClients) return;
    final max = _gutterScroll.position.maxScrollExtent;
    _gutterScroll.jumpTo(_editorScroll.offset.clamp(0.0, max));
  }

  @override
  void dispose() {
    _editorScroll.removeListener(_syncGutter);
    _editorScroll.dispose();
    _gutterScroll.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    _controller.tokens = t;
    _controller.language = widget.language;
    _controller.highlightEnvOnly = widget.highlightEnvOnly;
    final focused = _focusNode.hasFocus;

    final lineCount = '\n'.allMatches(_controller.text).length + 1;
    final lineHeightPx = t.fontSize * t.lineHeight;

    final editor = Stack(
      children: [
        EditableText(
          controller: _controller,
          focusNode: _focusNode,
          scrollController: _editorScroll,
          style: t.monoStyle,
          cursorColor: t.primary,
          backgroundCursorColor: t.textMuted,
          selectionColor: t.primary.withAlpha(70),
          maxLines: null,
          expands: widget.expands,
          onChanged: (v) {
            setState(() {});
            widget.onChanged?.call(v);
          },
        ),
        if (widget.hint != null && _controller.text.isEmpty)
          IgnorePointer(
            child: Text(
              widget.hint!,
              style: t.monoStyle.copyWith(color: t.textMuted),
            ),
          ),
      ],
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      constraints:
          widget.expands ? null : BoxConstraints(minHeight: widget.minHeight),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: focused ? t.primary : t.borderMuted),
      ),
      clipBehavior: Clip.hardEdge,
      // The Row below uses CrossAxisAlignment.stretch so the gutter matches
      // the editor height — but stretch with an unbounded parent height
      // forces infinite height on children and wedges the frame scheduler
      // (the !semantics.parentDataDirty flood). When the editor doesn't
      // expand and the parent gives no height bound (e.g. inside a
      // SingleChildScrollView or a non-flex Column slot), derive the height
      // from the content instead.
      child: LayoutBuilder(
        builder: (context, constraints) {
          final row = Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showLineNumbers)
                Container(
                  width: 42,
                  decoration: BoxDecoration(
                    color: t.panel.withAlpha(120),
                    border: Border(right: BorderSide(color: t.borderMuted)),
                  ),
                  padding: const EdgeInsets.only(top: 10),
                  child: ListView.builder(
                    controller: _gutterScroll,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: lineCount,
                    itemBuilder: (context, i) => SizedBox(
                      height: lineHeightPx,
                      child: Text(
                        '${i + 1}',
                        textAlign: TextAlign.center,
                        style: t.monoStyle.copyWith(
                          fontSize: t.fontSize - 2,
                          height: t.lineHeight * t.fontSize / (t.fontSize - 2),
                          color: t.textMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child:
                      widget.expands ? SizedBox.expand(child: editor) : editor,
                ),
              ),
            ],
          );
          if (widget.expands || constraints.hasBoundedHeight) return row;
          // 10px vertical padding on both sides of the EditableText.
          final contentHeight = lineCount * lineHeightPx + 20;
          return SizedBox(
            height: math.max(widget.minHeight, contentHeight),
            child: row,
          );
        },
      ),
    );
  }
}
