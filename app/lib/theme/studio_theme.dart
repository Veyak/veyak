import 'package:cupertino_ui/cupertino_ui.dart';

import '../bridge/models.dart' as m;

/// Parses `#RGB`, `#RRGGBB`, or `#RRGGBBAA` CSS color strings into Flutter [Color].
Color parseHexColor(String hex, {Color fallback = const Color(0xFF0A0C10)}) {
  var clean = hex.trim();
  if (clean.startsWith('#')) {
    clean = clean.substring(1);
  }
  if (clean.length == 3) {
    final r = clean[0] * 2;
    final g = clean[1] * 2;
    final b = clean[2] * 2;
    clean = 'FF$r$g$b';
  } else if (clean.length == 6) {
    clean = 'FF$clean';
  } else if (clean.length == 8) {
    // CSS #RRGGBBAA -> Flutter AARRGGBB
    final rgb = clean.substring(0, 6);
    final alpha = clean.substring(6, 8);
    clean = '$alpha$rgb';
  } else {
    return fallback;
  }
  final parsed = int.tryParse(clean, radix: 16);
  if (parsed == null) return fallback;
  return Color(parsed);
}

double parseCssRadius(String raw, {double fallback = 10.0}) {
  final numeric = double.tryParse(raw.replaceAll(RegExp(r'[^0-9.]'), ''));
  return numeric ?? fallback;
}

/// Studio design tokens — the fresh Veyak Studio visual language.
///
/// Derived from the Rust [m.Theme] + [m.FontSettings] models and carried
/// down the tree by [StudioThemeScope]; independent of the base design
/// library so custom themes keep full control of the palette.
@immutable
class StudioTheme {
  final Brightness brightness;
  final Color bg;
  final Color panel;
  final Color panelRaised;
  final Color border;
  final Color borderMuted;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color primaryHover;
  final Color secondary;
  final Color success;
  final Color error;
  final Color warning;
  final Color methodGet;
  final Color methodPost;
  final Color methodPut;
  final Color methodDelete;
  final Color methodPatch;
  final Color methodQuery;
  final Color methodWs;
  final Color methodGrpc;
  final Color methodGraphql;
  final double radiusMd;
  final double radiusLg;

  // Syntax colors
  final Color syntaxComment;
  final Color syntaxProperty;
  final Color syntaxString;
  final Color syntaxNumber;
  final Color syntaxNull;
  final Color syntaxFunction;
  final Color syntaxVariable;
  final Color syntaxAttribute;
  final Color syntaxClassName;
  final Color syntaxBoolean;
  final Color syntaxKeyword;
  final Color syntaxPunctuation;
  final Color syntaxOperator;

  // Font preferences
  final String appFontFamily;
  final String monoFontFamily;
  final double fontSize;
  final double lineHeight;
  final bool enableLigatures;

  const StudioTheme({
    required this.brightness,
    required this.bg,
    required this.panel,
    required this.panelRaised,
    required this.border,
    required this.borderMuted,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.primaryHover,
    required this.secondary,
    required this.success,
    required this.error,
    required this.warning,
    required this.methodGet,
    required this.methodPost,
    required this.methodPut,
    required this.methodDelete,
    required this.methodPatch,
    required this.methodQuery,
    required this.methodWs,
    required this.methodGrpc,
    required this.methodGraphql,
    required this.radiusMd,
    required this.radiusLg,
    required this.syntaxComment,
    required this.syntaxProperty,
    required this.syntaxString,
    required this.syntaxNumber,
    required this.syntaxNull,
    required this.syntaxFunction,
    required this.syntaxVariable,
    required this.syntaxAttribute,
    required this.syntaxClassName,
    required this.syntaxBoolean,
    required this.syntaxKeyword,
    required this.syntaxPunctuation,
    required this.syntaxOperator,
    required this.appFontFamily,
    required this.monoFontFamily,
    required this.fontSize,
    required this.lineHeight,
    required this.enableLigatures,
  });

  /// Fresh default: deep-ink surfaces, electric indigo accent, cyan support.
  static const defaultDark = StudioTheme(
    brightness: Brightness.dark,
    bg: Color(0xFF0A0C10),
    panel: Color(0xFF10131A),
    panelRaised: Color(0xFF161A24),
    border: Color(0xFF262C3B),
    borderMuted: Color(0xFF1A1E29),
    textPrimary: Color(0xFFE8ECF4),
    textSecondary: Color(0xFF9AA3B5),
    textMuted: Color(0xFF5D6577),
    primary: Color(0xFF6366F1),
    primaryHover: Color(0xFF818CF8),
    secondary: Color(0xFF22D3EE),
    success: Color(0xFF34D399),
    error: Color(0xFFFB7185),
    warning: Color(0xFFFBBF24),
    methodGet: Color(0xFF34D399),
    methodPost: Color(0xFF38BDF8),
    methodPut: Color(0xFFFBBF24),
    methodDelete: Color(0xFFFB7185),
    methodPatch: Color(0xFFA78BFA),
    methodQuery: Color(0xFF2DD4BF),
    methodWs: Color(0xFF22D3EE),
    methodGrpc: Color(0xFFFB923C),
    methodGraphql: Color(0xFFF472B6),
    radiusMd: 10.0,
    radiusLg: 14.0,
    syntaxComment: Color(0xFF6B7385),
    syntaxProperty: Color(0xFF7EB6FF),
    syntaxString: Color(0xFF98C379),
    syntaxNumber: Color(0xFFD19A66),
    syntaxNull: Color(0xFFE5C07B),
    syntaxFunction: Color(0xFF61AFEF),
    syntaxVariable: Color(0xFFE06C75),
    syntaxAttribute: Color(0xFFD19A66),
    syntaxClassName: Color(0xFFE5C07B),
    syntaxBoolean: Color(0xFF56B6C2),
    syntaxKeyword: Color(0xFFC678DD),
    syntaxPunctuation: Color(0xFFABB2BF),
    syntaxOperator: Color(0xFF56B6C2),
    appFontFamily: 'Inter',
    monoFontFamily: 'monospace',
    fontSize: 13.0,
    lineHeight: 1.5,
    enableLigatures: true,
  );

  factory StudioTheme.fromModel(m.Theme? theme, [m.FontSettings? font]) {
    const d = defaultDark;
    if (theme == null) {
      return font == null ? d : d.withFont(font);
    }
    final ui = theme.tokens.ui;
    final sx = theme.tokens.syntax;
    return StudioTheme(
      brightness: theme.variant == m.ThemeVariant.light
          ? Brightness.light
          : Brightness.dark,
      bg: parseHexColor(ui.colorBg, fallback: d.bg),
      panel: parseHexColor(ui.colorPanel, fallback: d.panel),
      panelRaised: parseHexColor(ui.colorPanelRaised, fallback: d.panelRaised),
      border: parseHexColor(ui.colorBorder, fallback: d.border),
      borderMuted: parseHexColor(ui.colorBorderMuted, fallback: d.borderMuted),
      textPrimary: parseHexColor(ui.colorTextPrimary, fallback: d.textPrimary),
      textSecondary:
          parseHexColor(ui.colorTextSecondary, fallback: d.textSecondary),
      textMuted: parseHexColor(ui.colorTextMuted, fallback: d.textMuted),
      primary: parseHexColor(ui.colorPrimary, fallback: d.primary),
      primaryHover:
          parseHexColor(ui.colorPrimaryHover, fallback: d.primaryHover),
      secondary: parseHexColor(ui.colorSecondary, fallback: d.secondary),
      success: parseHexColor(ui.colorSuccess, fallback: d.success),
      error: parseHexColor(ui.colorError, fallback: d.error),
      warning: parseHexColor(ui.colorWarning, fallback: d.warning),
      methodGet: parseHexColor(ui.methodGet, fallback: d.methodGet),
      methodPost: parseHexColor(ui.methodPost, fallback: d.methodPost),
      methodPut: parseHexColor(ui.methodPut, fallback: d.methodPut),
      methodDelete: parseHexColor(ui.methodDelete, fallback: d.methodDelete),
      methodPatch: parseHexColor(ui.methodPatch, fallback: d.methodPatch),
      methodQuery: parseHexColor(ui.methodQuery, fallback: d.methodQuery),
      methodWs: parseHexColor(ui.methodWs, fallback: d.methodWs),
      methodGrpc: parseHexColor(ui.methodGrpc, fallback: d.methodGrpc),
      methodGraphql:
          parseHexColor(ui.methodGraphql, fallback: d.methodGraphql),
      radiusMd: parseCssRadius(ui.radiusMd, fallback: d.radiusMd),
      radiusLg: parseCssRadius(ui.radiusLg, fallback: d.radiusLg),
      syntaxComment: parseHexColor(sx.comment, fallback: d.syntaxComment),
      syntaxProperty: parseHexColor(sx.property, fallback: d.syntaxProperty),
      syntaxString: parseHexColor(sx.string, fallback: d.syntaxString),
      syntaxNumber: parseHexColor(sx.number, fallback: d.syntaxNumber),
      syntaxNull: parseHexColor(sx.null_, fallback: d.syntaxNull),
      syntaxFunction: parseHexColor(sx.function, fallback: d.syntaxFunction),
      syntaxVariable: parseHexColor(sx.variable, fallback: d.syntaxVariable),
      syntaxAttribute: parseHexColor(sx.attribute, fallback: d.syntaxAttribute),
      syntaxClassName:
          parseHexColor(sx.className, fallback: d.syntaxClassName),
      syntaxBoolean: parseHexColor(sx.boolean, fallback: d.syntaxBoolean),
      syntaxKeyword: parseHexColor(sx.keyword, fallback: d.syntaxKeyword),
      syntaxPunctuation:
          parseHexColor(sx.punctuation, fallback: d.syntaxPunctuation),
      syntaxOperator: parseHexColor(sx.operator_, fallback: d.syntaxOperator),
      appFontFamily: font?.appFontFamily ?? d.appFontFamily,
      monoFontFamily: _cleanMonoFont(font?.fontFamily ?? d.monoFontFamily),
      fontSize: (font?.fontSize ?? 13).toDouble(),
      lineHeight: (font?.lineHeight ?? 1.5).toDouble(),
      enableLigatures: font?.enableLigatures ?? true,
    );
  }

  static String _cleanMonoFont(String raw) {
    final first =
        raw.split(',').first.trim().replaceAll('"', '').replaceAll("'", '');
    return first.isEmpty ? 'monospace' : first;
  }

  static String _cleanAppFont(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty || clean.toLowerCase() == 'system ui') {
      return '';
    }
    return clean;
  }

  StudioTheme withFont(m.FontSettings font) => StudioTheme(
        brightness: brightness,
        bg: bg,
        panel: panel,
        panelRaised: panelRaised,
        border: border,
        borderMuted: borderMuted,
        textPrimary: textPrimary,
        textSecondary: textSecondary,
        textMuted: textMuted,
        primary: primary,
        primaryHover: primaryHover,
        secondary: secondary,
        success: success,
        error: error,
        warning: warning,
        methodGet: methodGet,
        methodPost: methodPost,
        methodPut: methodPut,
        methodDelete: methodDelete,
        methodPatch: methodPatch,
        methodQuery: methodQuery,
        methodWs: methodWs,
        methodGrpc: methodGrpc,
        methodGraphql: methodGraphql,
        radiusMd: radiusMd,
        radiusLg: radiusLg,
        syntaxComment: syntaxComment,
        syntaxProperty: syntaxProperty,
        syntaxString: syntaxString,
        syntaxNumber: syntaxNumber,
        syntaxNull: syntaxNull,
        syntaxFunction: syntaxFunction,
        syntaxVariable: syntaxVariable,
        syntaxAttribute: syntaxAttribute,
        syntaxClassName: syntaxClassName,
        syntaxBoolean: syntaxBoolean,
        syntaxKeyword: syntaxKeyword,
        syntaxPunctuation: syntaxPunctuation,
        syntaxOperator: syntaxOperator,
        appFontFamily: _cleanAppFont(font.appFontFamily),
        monoFontFamily: _cleanMonoFont(font.fontFamily),
        fontSize: font.fontSize.toDouble(),
        lineHeight: font.lineHeight,
        enableLigatures: font.enableLigatures,
      );

  Color methodColor(String label) {
    switch (label.toUpperCase()) {
      case 'GET':
        return methodGet;
      case 'POST':
        return methodPost;
      case 'PUT':
        return methodPut;
      case 'DELETE':
        return methodDelete;
      case 'PATCH':
        return methodPatch;
      case 'QUERY':
        return methodQuery;
      case 'WS':
        return methodWs;
      case 'GRPC':
        return methodGrpc;
      case 'GRAPHQL':
      case 'GQL':
        return methodGraphql;
      default:
        return textMuted;
    }
  }

  Color statusColor(int status) {
    if (status == 0) return error;
    if (status < 300) return success;
    if (status < 400) return secondary;
    if (status < 500) return warning;
    return error;
  }

  /// Brand gradient used for hero moments (logo mark, primary CTA edge).
  LinearGradient get brandGradient =>
      LinearGradient(colors: [primary, secondary]);

  TextStyle get monoStyle => TextStyle(
        fontFamily: monoFontFamily,
        fontFamilyFallback: const ['Fira Code', 'JetBrains Mono', 'monospace'],
        fontSize: fontSize,
        height: lineHeight,
        color: textPrimary,
        fontFeatures:
            enableLigatures ? null : const [FontFeature.disable('liga')],
      );

  TextStyle get sectionLabelStyle => TextStyle(
        color: textMuted,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      );

  /// Foundation theme fed to `CupertinoApp`; [StudioThemeScope] carries the
  /// full token bag to the widgets.
  CupertinoThemeData toCupertinoThemeData() {
    return CupertinoThemeData(
      brightness: brightness,
      primaryColor: primary,
      scaffoldBackgroundColor: bg,
      barBackgroundColor: panelRaised,
      textTheme: CupertinoTextThemeData(
        primaryColor: primary,
        textStyle: TextStyle(
          color: textPrimary,
          fontSize: 13,
          fontFamily: appFontFamily.isEmpty ? null : appFontFamily,
        ),
      ),
    );
  }
}

/// Inherited scope carrying the active Studio token bag.
class StudioThemeScope extends InheritedWidget {
  final StudioTheme tokens;

  const StudioThemeScope({
    super.key,
    required this.tokens,
    required super.child,
  });

  static StudioTheme maybeOf(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<StudioThemeScope>();
    return scope?.tokens ?? StudioTheme.defaultDark;
  }

  @override
  bool updateShouldNotify(StudioThemeScope oldWidget) =>
      oldWidget.tokens != tokens;
}

extension StudioBuildContextTheme on BuildContext {
  StudioTheme get studio => StudioThemeScope.maybeOf(this);
}
