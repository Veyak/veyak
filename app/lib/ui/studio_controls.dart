import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoAdaptiveTextSelectionToolbar,
        cupertinoDesktopTextSelectionHandleControls;
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/services.dart'
    show KeyDownEvent, LogicalKeyboardKey, TextInputAction;
import 'package:flutter/widgets.dart';

import '../theme/studio_theme.dart';

export 'package:flutter/cupertino.dart' show CupertinoIcons;

/// Fresh Studio control kit — buttons, fields, chips, tabs, menus, modals.
/// Everything is built on `package:flutter/widgets.dart` primitives and
/// styled purely from [StudioTheme] tokens.

// ---------------------------------------------------------------------------
// Buttons
// ---------------------------------------------------------------------------

enum StudioButtonKind { primary, ghost, subtle, danger }

class StudioButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final StudioButtonKind kind;
  final bool compact;
  final bool busy;

  const StudioButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.kind = StudioButtonKind.subtle,
    this.compact = false,
    this.busy = false,
  });

  @override
  State<StudioButton> createState() => _StudioButtonState();
}

class _StudioButtonState extends State<StudioButton> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final enabled = widget.onPressed != null && !widget.busy;

    Color bg;
    Color fg;
    Border? border;
    switch (widget.kind) {
      case StudioButtonKind.primary:
        bg = enabled
            ? (_pressed
                ? t.primary
                : _hover
                    ? t.primaryHover
                    : t.primary)
            : t.primary.withAlpha(90);
        fg = const Color(0xFFFFFFFF);
      case StudioButtonKind.danger:
        bg = _hover && enabled ? t.error.withAlpha(40) : t.error.withAlpha(24);
        fg = t.error;
        border = Border.all(color: t.error.withAlpha(90));
      case StudioButtonKind.ghost:
        bg = _hover && enabled ? t.panelRaised : const Color(0x00000000);
        fg = t.textSecondary;
        border = Border.all(color: t.border);
      case StudioButtonKind.subtle:
        bg = _hover && enabled ? t.border.withAlpha(120) : t.panelRaised;
        fg = t.textPrimary;
        border = Border.all(color: t.borderMuted);
    }

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() {
        _hover = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: () => setState(() => _pressed = false),
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 10 : 14,
            vertical: widget.compact ? 5 : 8,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(t.radiusMd),
            border: border,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.busy)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: StudioSpinner(size: 12),
                )
              else if (widget.icon != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(widget.icon, size: 13, color: fg),
                ),
              Text(
                widget.label,
                style: TextStyle(
                  color: fg,
                  fontSize: widget.compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StudioIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final bool active;
  final Color? color;

  const StudioIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = 28,
    this.active = false,
    this.color,
  });

  @override
  State<StudioIconButton> createState() => _StudioIconButtonState();
}

class _StudioIconButtonState extends State<StudioIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final enabled = widget.onTap != null;
    final iconColor = widget.color ??
        (widget.active
            ? t.primary
            : _hover && enabled
                ? t.textPrimary
                : t.textSecondary);

    Widget box = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: widget.active
                ? t.primary.withAlpha(28)
                : _hover && enabled
                    ? t.panelRaised
                    : const Color(0x00000000),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(widget.icon, size: widget.size * 0.52, color: iconColor),
        ),
      ),
    );

    final tip = widget.tooltip;
    if (tip == null) return box;
    return StudioTooltip(message: tip, child: box);
  }
}

// ---------------------------------------------------------------------------
// Tooltip (lightweight overlay tooltip)
// ---------------------------------------------------------------------------

class StudioTooltip extends StatefulWidget {
  final String message;
  final Widget child;
  const StudioTooltip({super.key, required this.message, required this.child});

  @override
  State<StudioTooltip> createState() => _StudioTooltipState();
}

class _StudioTooltipState extends State<StudioTooltip> {
  OverlayEntry? _entry;
  bool _hovering = false;

  void _show() {
    _hovering = true;
    // Defer overlay insertion to post-frame: hover events can arrive while
    // the tree is mid-layout (e.g. during a theme-preview rebuild), and
    // inserting an OverlayEntry then trips semantics assertions.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The cursor may have exited before this frame — never insert a
      // tooltip for a widget that is no longer hovered (that orphaned the
      // overlay: nothing would ever remove it).
      if (!mounted || !_hovering) return;
      _showNow();
    });
  }

  void _showNow() {
    if (_entry != null) return; // already showing
    final t = context.studio;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final pos = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.of(context).size;

    // Estimate tooltip size; clamp inside the window and flip above the
    // widget when there is no room below.
    const estimatedHeight = 24.0;
    final below = pos.dy + box.size.height + 6;
    final fitsBelow = below + estimatedHeight <= screen.height - 4;
    final top = fitsBelow ? below : pos.dy - estimatedHeight - 6;

    _entry = OverlayEntry(
      builder: (_) {
        final text = Text(
          widget.message,
          style: TextStyle(
            color: t.textPrimary,
            fontSize: 11,
            decoration: TextDecoration.none,
            fontWeight: FontWeight.w500,
          ),
        );
        final left = pos.dx.clamp(4.0, (screen.width - 90).clamp(4.0, screen.width));
        return Positioned(
          left: left,
          top: top.clamp(4.0, screen.height - estimatedHeight - 4),
          child: IgnorePointer(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (screen.width - left - 12)
                    .clamp(80.0, screen.width - 24),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: t.panelRaised,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: t.border),
                  boxShadow: const [
                    BoxShadow(color: Color(0x66000000), blurRadius: 10),
                  ],
                ),
                child: text,
              ),
            ),
          ),
        );
      },
    );
    Overlay.of(context).insert(_entry!);
  }

  void _hide() {
    _hovering = false;
    final entry = _entry;
    _entry = null;
    if (entry == null) return;
    // Defer removal like _show defers insertion: pointer-exit can arrive
    // mid-layout (the widget moved out from under the cursor during a
    // rebuild), and removing an OverlayEntry then trips the semantics
    // assertions (!semantics.parentDataDirty flood).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Guard against double-removal (dispose after _hide, or two exits).
      if (entry.mounted) entry.remove();
    });
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _show(),
      onExit: (_) => _hide(),
      child: widget.child,
    );
  }
}

// ---------------------------------------------------------------------------
// Text field
// ---------------------------------------------------------------------------

class StudioField extends StatefulWidget {
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool mono;
  final bool dense;
  final bool autofocus;
  final bool obscure;
  final TextInputAction? textInputAction;

  const StudioField({
    super.key,
    this.controller,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.mono = false,
    this.dense = false,
    this.autofocus = false,
    this.obscure = false,
    this.textInputAction,
  });

  @override
  State<StudioField> createState() => _StudioFieldState();
}

class _StudioFieldState extends State<StudioField> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _ownsController = false;
  bool _ownsFocus = false;
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController();
    _ownsFocus = widget.focusNode == null;
    _focusNode = widget.focusNode ?? FocusNode();
    _focusNode.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(StudioField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (_ownsController) _controller.dispose();
      _ownsController = widget.controller == null;
      _controller = widget.controller ?? TextEditingController();
    }
    if (widget.focusNode != oldWidget.focusNode) {
      _focusNode.removeListener(_onFocus);
      if (_ownsFocus) _focusNode.dispose();
      _ownsFocus = widget.focusNode == null;
      _focusNode = widget.focusNode ?? FocusNode();
      _focusNode.addListener(_onFocus);
    }
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focusNode.removeListener(_onFocus);
    if (_ownsFocus) _focusNode.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final focused = _focusNode.hasFocus;
    final style = widget.mono
        ? t.monoStyle
        : TextStyle(color: t.textPrimary, fontSize: 12.5, height: 1.4);

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        padding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: widget.dense ? 5 : 8,
        ),
        decoration: BoxDecoration(
          color: focused ? t.bg : t.panel,
          borderRadius: BorderRadius.circular(t.radiusMd),
          border: Border.all(
            color: focused
                ? t.primary
                : _hover
                    ? t.border
                    : t.borderMuted,
          ),
        ),
        child: Stack(
          children: [
            EditableText(
              controller: _controller,
              focusNode: _focusNode,
              style: style,
              cursorColor: t.primary,
              backgroundCursorColor: t.textMuted,
              selectionColor: t.primary.withAlpha(70),
              obscureText: widget.obscure,
              autofocus: widget.autofocus,
              maxLines: 1,
              textInputAction:
                  widget.textInputAction ?? TextInputAction.done,
              onChanged: (v) {
                setState(() {});
                widget.onChanged?.call(v);
              },
              onSubmitted: widget.onSubmitted,
            ),
            if (widget.hint != null && _controller.text.isEmpty)
              IgnorePointer(
                child: Text(
                  widget.hint!,
                  style: style.copyWith(color: t.textMuted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chips, badges, labels
// ---------------------------------------------------------------------------

class StudioChip extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? color;

  const StudioChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.color,
  });

  @override
  State<StudioChip> createState() => _StudioChipState();
}

class _StudioChipState extends State<StudioChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final accent = widget.color ?? t.primary;
    return MouseRegion(
      cursor:
          widget.onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: widget.selected
                ? accent.withAlpha(36)
                : _hover
                    ? t.panelRaised
                    : const Color(0x00000000),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.selected ? accent.withAlpha(140) : t.borderMuted,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.selected ? accent : t.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class MethodBadge extends StatelessWidget {
  final String label;
  final bool filled;
  const MethodBadge({super.key, required this.label, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final c = t.methodColor(label);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: filled ? c.withAlpha(34) : const Color(0x00000000),
        borderRadius: BorderRadius.circular(6),
        border: filled ? null : Border.all(color: c.withAlpha(110)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: c,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionLabel(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Row(
      children: [
        Text(text.toUpperCase(), style: t.sectionLabelStyle),
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Segmented control (request/response sub-tabs)
// ---------------------------------------------------------------------------

class StudioSegmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelect;

  const StudioSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in options)
            _Segment<T>(
              label: label,
              selected: value == selected,
              onTap: () => onSelect(value),
            ),
        ],
      ),
    );
  }
}

class _Segment<T> extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Segment(
      {required this.label, required this.selected, required this.onTap});

  @override
  State<_Segment<T>> createState() => _SegmentState<T>();
}

class _SegmentState<T> extends State<_Segment<T>> {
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: widget.selected
                ? t.panelRaised
                : _hover
                    ? t.panel
                    : const Color(0x00000000),
            borderRadius: BorderRadius.circular(t.radiusMd - 3),
            border: Border.all(
              color: widget.selected ? t.border : const Color(0x00000000),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.selected ? t.textPrimary : t.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Underline tab strip (response panel tabs etc.)
// ---------------------------------------------------------------------------

class StudioUnderlineTabs<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onSelect;

  const StudioUnderlineTabs({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    // Horizontally scrollable so narrow split panes never overflow.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in options)
            _UnderlineTab(
              label: label,
              selected: value == selected,
              accent: t.primary,
              onTap: () => onSelect(value),
            ),
        ],
      ),
    );
  }
}

class _UnderlineTab extends StatefulWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  const _UnderlineTab({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  State<_UnderlineTab> createState() => _UnderlineTabState();
}

class _UnderlineTabState extends State<_UnderlineTab> {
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: widget.selected
                    ? widget.accent
                    : const Color(0x00000000),
                width: 2,
              ),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.selected
                  ? t.textPrimary
                  : _hover
                      ? t.textPrimary
                      : t.textSecondary,
              fontSize: 12,
              fontWeight:
                  widget.selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Toggle
// ---------------------------------------------------------------------------

class StudioToggle extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  const StudioToggle({super.key, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final enabled = onChanged != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 34,
          height: 19,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? t.primary : t.border,
            borderRadius: BorderRadius.circular(999),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 120),
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 15,
              height: 15,
              decoration: const BoxDecoration(
                color: Color(0xFFFFFFFF),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Spinner
// ---------------------------------------------------------------------------

class StudioSpinner extends StatefulWidget {
  final double size;
  final Color? color;
  const StudioSpinner({super.key, this.size = 16, this.color});

  @override
  State<StudioSpinner> createState() => _StudioSpinnerState();
}

class _StudioSpinnerState extends State<StudioSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Transform.rotate(
        angle: _c.value * 6.28318,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _ArcPainter(color: widget.color ?? t.primary),
          ),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  final Color color;
  _ArcPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Offset.zero & size,
      0,
      4.2,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => false;
}

// ---------------------------------------------------------------------------
// Popup menu
// ---------------------------------------------------------------------------

class StudioMenuItem {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool destructive;

  /// Optional icon tint — e.g. success for "create", secondary for "edit".
  final Color? iconColor;
  final bool isDivider;

  /// Non-clickable section label used to group menu sections.
  final bool isHeader;

  const StudioMenuItem({
    required this.label,
    this.icon,
    this.onTap,
    this.destructive = false,
    this.iconColor,
  })  : isDivider = false,
        isHeader = false;

  const StudioMenuItem.divider()
      : label = '',
        icon = null,
        onTap = null,
        destructive = false,
        iconColor = null,
        isDivider = true,
        isHeader = false;

  const StudioMenuItem.header(this.label)
      : icon = null,
        onTap = null,
        destructive = false,
        iconColor = null,
        isDivider = false,
        isHeader = true;
}

/// Shows a Studio-styled popup menu anchored below [anchor]'s render box.
void showStudioMenu(
  BuildContext anchor,
  List<StudioMenuItem> items, {
  double width = 200,
  bool alignRight = false,
}) {
  final box = anchor.findRenderObject() as RenderBox?;
  if (box == null) return;
  final pos = box.localToGlobal(Offset.zero);
  final left =
      alignRight ? pos.dx + box.size.width - width : pos.dx;
  showStudioMenuAt(
    anchor,
    Offset(left, pos.dy + box.size.height + 4),
    items,
    width: width,
  );
}

/// Shows a Studio-styled popup menu at an absolute position.
void showStudioMenuAt(
  BuildContext context,
  Offset at,
  List<StudioMenuItem> items, {
  double width = 200,
}) {
  final t = context.studio;
  final overlay = Overlay.of(context);
  final screen = MediaQuery.of(context).size;
  // Estimate height (34/row + 9/divider + padding) and clamp the menu
  // inside the window so it never spills past the edges.
  final estimatedHeight = items.fold<double>(
        12,
        (sum, item) =>
            sum + (item.isDivider ? 9 : item.isHeader ? 26 : 34),
      ).clamp(40.0, screen.height - 16);
  final left = at.dx.clamp(4.0, (screen.width - width - 4).clamp(4.0, screen.width));
  final top = at.dy.clamp(4.0, (screen.height - estimatedHeight - 4).clamp(4.0, screen.height));
  late OverlayEntry entry;

  entry = OverlayEntry(
    builder: (context) => Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => entry.remove(),
            onSecondaryTap: () => entry.remove(),
          ),
        ),
        Positioned(
          left: left,
          top: top,
          width: width,
          child: Container(
            constraints: BoxConstraints(maxHeight: screen.height - 16),
            decoration: BoxDecoration(
              color: t.panelRaised,
              borderRadius: BorderRadius.circular(t.radiusMd),
              border: Border.all(color: t.border, width: 1.2),
              boxShadow: const [
                BoxShadow(
                  color: Color(0xAA000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(t.radiusMd),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final item in items)
                      item.isDivider
                          ? Container(height: 1, color: t.borderMuted)
                          : item.isHeader
                              ? Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      12, 8, 12, 4),
                                  child: Text(
                                    item.label.toUpperCase(),
                                    style: TextStyle(
                                      color: t.textMuted,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.8,
                                      decoration: TextDecoration.none,
                                    ),
                                  ),
                                )
                              : _StudioMenuTile(
                                  item: item,
                                  onSelected: () {
                                    entry.remove();
                                    item.onTap?.call();
                                  },
                                ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
  overlay.insert(entry);
}

class _StudioMenuTile extends StatefulWidget {
  final StudioMenuItem item;
  final VoidCallback onSelected;
  const _StudioMenuTile({required this.item, required this.onSelected});

  @override
  State<_StudioMenuTile> createState() => _StudioMenuTileState();
}

class _StudioMenuTileState extends State<_StudioMenuTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final item = widget.item;
    final color = item.destructive ? t.error : t.textPrimary;
    final iconColor = item.destructive
        ? t.error
        : (item.iconColor ?? t.textSecondary);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onSelected,
        child: Container(
          color: _hover ? t.primary.withAlpha(22) : const Color(0x00000000),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              if (item.icon != null) ...[
                Icon(item.icon, size: 13, color: iconColor),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  item.label,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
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

// ---------------------------------------------------------------------------
// Modal & drawer scaffolds
// ---------------------------------------------------------------------------

/// Centered modal over a dimmed backdrop. Tap backdrop or [onClose] to exit.
class StudioModal extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  final Widget child;
  final double width;
  final double? height;
  final List<Widget>? actions;

  const StudioModal({
    super.key,
    required this.title,
    required this.onClose,
    required this.child,
    this.width = 520,
    this.height,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: const Color(0xB3000000)),
          ),
        ),
        Center(
          child: Container(
            width: width,
            height: height,
            constraints: const BoxConstraints(maxHeight: 640),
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
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      StudioIconButton(
                        icon: CupertinoIcons.xmark,
                        onTap: onClose,
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: t.borderMuted),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: child,
                  ),
                ),
                if (actions != null) ...[
                  Container(height: 1, color: t.borderMuted),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: actions!,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Right-anchored drawer over a dimmed backdrop.
class StudioDrawer extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  final Widget child;
  final double width;
  final List<Widget>? headerActions;

  const StudioDrawer({
    super.key,
    required this.title,
    required this.onClose,
    required this.child,
    this.width = 380,
    this.headerActions,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: const Color(0x8A000000)),
          ),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: width,
          child: Container(
            decoration: BoxDecoration(
              color: t.panel,
              border: Border(left: BorderSide(color: t.border)),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 30),
              ],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ...?headerActions,
                      StudioIconButton(
                        icon: CupertinoIcons.xmark,
                        onTap: onClose,
                      ),
                    ],
                  ),
                ),
                Container(height: 1, color: t.borderMuted),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Prompt & confirm dialogs
// ---------------------------------------------------------------------------

/// Shows a small centered prompt with a single text field.
/// Returns the entered value, or null when cancelled.
Future<String?> showStudioPrompt(
  BuildContext context, {
  required String title,
  String initial = '',
  String hint = '',
  String confirmLabel = 'Save',
}) {
  final completer = Completer<String?>();
  late OverlayEntry entry;
  final controller = TextEditingController(text: initial);

  void close([String? value]) {
    if (completer.isCompleted) return;
    completer.complete(value);
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (ctx) => _StudioPromptOverlay(
      title: title,
      hint: hint,
      confirmLabel: confirmLabel,
      controller: controller,
      onSubmit: (v) => close(v),
      onCancel: () => close(),
    ),
  );
  Overlay.of(context).insert(entry);
  return completer.future;
}

/// Show a modal overlay built on [StudioModal] (or any widget) with a
/// dimmed backdrop. The builder receives a `close` callback that pops the
/// overlay and completes the future with an optional value.
Future<T?> showStudioOverlay<T>(
  BuildContext context,
  Widget Function(BuildContext context, void Function([T? value]) close)
      builder,
) {
  final completer = Completer<T?>();
  late OverlayEntry entry;

  void close([T? value]) {
    if (completer.isCompleted) return;
    completer.complete(value);
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (ctx) => Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: () => close(),
            child: Container(color: const Color(0x88000000)),
          ),
        ),
        Center(child: builder(ctx, close)),
      ],
    ),
  );
  Overlay.of(context).insert(entry);
  return completer.future;
}

class _StudioPromptOverlay extends StatefulWidget {
  final String title;
  final String hint;
  final String confirmLabel;
  final TextEditingController controller;
  final ValueChanged<String> onSubmit;
  final VoidCallback onCancel;

  const _StudioPromptOverlay({
    required this.title,
    required this.hint,
    required this.confirmLabel,
    required this.controller,
    required this.onSubmit,
    required this.onCancel,
  });

  @override
  State<_StudioPromptOverlay> createState() => _StudioPromptOverlayState();
}

class _StudioPromptOverlayState extends State<_StudioPromptOverlay> {
  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.onCancel,
            child: Container(color: const Color(0xB3000000)),
          ),
        ),
        Center(
          child: Container(
            width: 380,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: t.panel,
              borderRadius: BorderRadius.circular(t.radiusLg),
              border: Border.all(color: t.border),
              boxShadow: const [
                BoxShadow(color: Color(0x99000000), blurRadius: 40),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.title,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                StudioField(
                  controller: widget.controller,
                  hint: widget.hint,
                  autofocus: true,
                  onSubmitted: widget.onSubmit,
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    StudioButton(
                      label: 'Cancel',
                      kind: StudioButtonKind.ghost,
                      compact: true,
                      onPressed: widget.onCancel,
                    ),
                    const SizedBox(width: 8),
                    StudioButton(
                      label: widget.confirmLabel,
                      kind: StudioButtonKind.primary,
                      compact: true,
                      onPressed: () =>
                          widget.onSubmit(widget.controller.text),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Shows a small centered confirmation dialog. Resolves true on confirm.
Future<bool> showStudioConfirm(
  BuildContext context, {
  required String title,
  String? message,
  String confirmLabel = 'Delete',
  bool destructive = true,
}) {
  final completer = Completer<bool>();
  late OverlayEntry entry;

  void close(bool value) {
    if (completer.isCompleted) return;
    completer.complete(value);
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (ctx) {
      final t = ctx.studio;
      return EscDismiss(
        onDismiss: () => close(false),
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => close(false),
                child: Container(color: const Color(0xB3000000)),
              ),
            ),
          Center(
            child: Container(
              width: 380,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: t.panel,
                borderRadius: BorderRadius.circular(t.radiusLg),
                border: Border.all(color: t.border),
                boxShadow: const [
                  BoxShadow(color: Color(0x99000000), blurRadius: 40),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      message,
                      style: TextStyle(color: t.textSecondary, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      StudioButton(
                        label: 'Cancel',
                        kind: StudioButtonKind.ghost,
                        compact: true,
                        onPressed: () => close(false),
                      ),
                      const SizedBox(width: 8),
                      StudioButton(
                        label: confirmLabel,
                        kind: destructive
                            ? StudioButtonKind.danger
                            : StudioButtonKind.primary,
                        compact: true,
                        onPressed: () => close(true),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          ],
        ),
      );
    },
  );
  Overlay.of(context).insert(entry);
  return completer.future;
}

/// Wraps overlay content so Esc dismisses it. The overlay lives in the root
/// Overlay (outside the shell's focus tree), so the wrapper must explicitly
/// claim focus — autofocus alone loses to the shell's focused node.
class EscDismiss extends StatefulWidget {
  final VoidCallback onDismiss;
  final Widget child;
  const EscDismiss({super.key, required this.onDismiss, required this.child});

  @override
  State<EscDismiss> createState() => _EscDismissState();
}

class _EscDismissState extends State<EscDismiss> {
  final FocusNode _node = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _node.requestFocus();
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape) {
          widget.onDismiss();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: widget.child,
    );
  }
}

/// Shows a centered modal list of options and resolves with the picked
/// value, or null when dismissed.
Future<T?> showStudioPicker<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> options,
  IconData icon = CupertinoIcons.doc_text,
}) {
  final completer = Completer<T?>();
  late OverlayEntry entry;

  void close([T? value]) {
    if (completer.isCompleted) return;
    completer.complete(value);
    entry.remove();
  }

  entry = OverlayEntry(
    builder: (ctx) {
      final t = ctx.studio;
      return EscDismiss(
        onDismiss: () => close(),
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => close(),
                child: Container(color: const Color(0xB3000000)),
              ),
            ),
          Center(
            child: Container(
              width: 380,
              constraints: const BoxConstraints(maxHeight: 420),
              decoration: BoxDecoration(
                color: t.panel,
                borderRadius: BorderRadius.circular(t.radiusLg),
                border: Border.all(color: t.border),
                boxShadow: const [
                  BoxShadow(color: Color(0x99000000), blurRadius: 40),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                    child: Text(
                      title,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(height: 1, color: t.borderMuted),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(8),
                      children: [
                        for (final (value, label) in options)
                          _StudioPickerRow(
                            label: label,
                            icon: icon,
                            onTap: () => close(value),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          ],
        ),
      );
    },
  );
  Overlay.of(context).insert(entry);
  return completer.future;
}

class _StudioPickerRow extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _StudioPickerRow({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  State<_StudioPickerRow> createState() => _StudioPickerRowState();
}

class _StudioPickerRowState extends State<_StudioPickerRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hover ? t.panelRaised : const Color(0x00000000),
            borderRadius: BorderRadius.circular(t.radiusMd),
          ),
          child: Row(
            children: [
              Icon(widget.icon, size: 14, color: t.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.label,
                  style: TextStyle(color: t.textPrimary, fontSize: 12.5),
                  overflow: TextOverflow.ellipsis,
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
// Empty placeholder
// ---------------------------------------------------------------------------

class StudioPlaceholder extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  const StudioPlaceholder({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 30, color: t.textMuted),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              color: t.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: TextStyle(color: t.textMuted, fontSize: 11.5),
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Selectable text (widgets-only replacement for material's SelectableText)
// ---------------------------------------------------------------------------

class _SpanController extends TextEditingController {
  final InlineSpan span;

  // The controller value must carry the plain text — EditableText validates
  // selections against `value.text`, so an empty value clamps every
  // selection to collapsed(0) and copies nothing (material's
  // SelectableText does the same `super(text: textSpan.toPlainText())`).
  _SpanController(this.span) : super(text: span.toPlainText());

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final s = span;
    if (s is TextSpan) return s;
    return TextSpan(style: style, children: [s]);
  }
}

/// Read-only selectable text built on [EditableText] so the app stays free
/// of the material library.
class StudioSelectableText extends StatefulWidget {
  final InlineSpan _span;

  factory StudioSelectableText(String text, {Key? key, TextStyle? style}) {
    return StudioSelectableText._(
      key: key,
      span: TextSpan(text: text, style: style),
    );
  }

  factory StudioSelectableText.rich(TextSpan span, {Key? key}) {
    return StudioSelectableText._(key: key, span: span);
  }

  const StudioSelectableText._({super.key, required InlineSpan span})
      : _span = span;

  @override
  State<StudioSelectableText> createState() => _StudioSelectableTextState();
}

class _StudioSelectableTextState extends State<StudioSelectableText>
    implements TextSelectionGestureDetectorBuilderDelegate {
  late TextEditingController _controller = _SpanController(widget._span);
  final FocusNode _focus = FocusNode();

  // Bare EditableText has no widget-level selection gestures — only the
  // render object's tap recognizer — so drag-select, double-tap word select
  // and the right-click copy menu never worked. Wrap it with the same
  // gesture-detector builder material's SelectableText uses.
  late final TextSelectionGestureDetectorBuilder _gestureBuilder =
      TextSelectionGestureDetectorBuilder(delegate: this);

  @override
  final GlobalKey<EditableTextState> editableTextKey =
      GlobalKey<EditableTextState>();

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  @override
  void didUpdateWidget(StudioSelectableText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget._span, widget._span)) {
      _controller.dispose();
      _controller = _SpanController(widget._span);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    // EditableText with maxLines: null expands to the max height
    // constraint — infinite inside a SingleChildScrollView, which throws
    // "RenderEditable was given an infinite size" and floods semantics
    // assertions. Measure the span and hand it a bounded height instead.
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: widget._span,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        );
        if (constraints.maxWidth.isFinite) {
          // Bounded width (wrap mode): wrap to fit, height = content.
          painter.layout(maxWidth: constraints.maxWidth);
          return SizedBox(
            width: constraints.maxWidth,
            height: painter.height,
            child: _editable(t),
          );
        }
        // Unbounded width (horizontal scroll, wrap off): measure the
        // natural width so the field gets finite constraints.
        painter.layout();
        return SizedBox(
          width: painter.width,
          height: painter.height,
          child: _editable(t),
        );
      },
    );
  }

  Widget _editable(StudioTheme t) {
    return _gestureBuilder.buildGestureDetector(
      behavior: HitTestBehavior.translucent,
      child: EditableText(
        key: editableTextKey,
        controller: _controller,
        focusNode: _focus,
        readOnly: true,
        rendererIgnoresPointer: true,
        style: t.monoStyle,
        cursorColor: t.primary,
        backgroundCursorColor: t.textMuted,
        selectionColor: t.primary.withAlpha(70),
        selectionControls: cupertinoDesktopTextSelectionHandleControls,
        contextMenuBuilder: (context, editableTextState) =>
            CupertinoAdaptiveTextSelectionToolbar.editableText(
          editableTextState: editableTextState,
        ),
        maxLines: null,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scroll wrapper with themed scrollbar
// ---------------------------------------------------------------------------

class StudioScroll extends StatefulWidget {
  final Widget child;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;
  final Axis axis;

  const StudioScroll({
    super.key,
    required this.child,
    this.controller,
    this.padding,
    this.axis = Axis.vertical,
  });

  @override
  State<StudioScroll> createState() => _StudioScrollState();
}

class _StudioScrollState extends State<StudioScroll> {
  // RawScrollbar with a null controller falls back to the ambient
  // PrimaryScrollController, which this app never registers — every
  // StudioScroll then logged "Scrollbar's ScrollController has no
  // ScrollPosition attached". Use an internal controller instead.
  ScrollController? _fallback;

  ScrollController get _effective =>
      widget.controller ?? (_fallback ??= ScrollController());

  @override
  void dispose() {
    _fallback?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return RawScrollbar(
      controller: _effective,
      thumbVisibility: true,
      thickness: 8,
      radius: const Radius.circular(99),
      thumbColor: t.border,
      child: SingleChildScrollView(
        controller: _effective,
        scrollDirection: widget.axis,
        padding: widget.padding,
        child: widget.child,
      ),
    );
  }
}
