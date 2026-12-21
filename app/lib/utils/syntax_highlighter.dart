import 'package:flutter/widgets.dart';

import '../theme/studio_theme.dart';



enum CodeLanguage { json, graphql, javascript, python, go, rust, xml, plain }

/// Lightweight syntax highlighter mapping source tokens to [StudioTheme] syntax colors.
class SyntaxHighlighter {
  SyntaxHighlighter._();

  static TextSpan highlight(
    String code,
    CodeLanguage language,
    StudioTheme tokens, {
    TextStyle? baseStyle,
  }) {
    final base = baseStyle ?? tokens.monoStyle;
    if (code.isEmpty || language == CodeLanguage.plain) {
      return TextSpan(text: code, style: base);
    }
    // Bound huge payloads smoothly so typing/rendering stays 60fps.
    if (code.length > 200000) {
      return TextSpan(text: code, style: base);
    }

    switch (language) {
      case CodeLanguage.json:
        return _highlightJson(code, tokens, base);
      case CodeLanguage.graphql:
        return _highlightGeneric(
          code,
          tokens,
          base,
          commentPrefix: '#',
          keywords: const {
            'query',
            'mutation',
            'subscription',
            'fragment',
            'on',
            'type',
            'input',
            'enum',
            'interface',
            'union',
            'scalar',
            'true',
            'false',
            'null',
          },
          highlightVars: true,
        );
      case CodeLanguage.python:
        return _highlightGeneric(
          code,
          tokens,
          base,
          commentPrefix: '#',
          keywords: const {
            'def',
            'return',
            'if',
            'elif',
            'else',
            'for',
            'while',
            'in',
            'import',
            'from',
            'as',
            'try',
            'except',
            'True',
            'False',
            'None',
            'assert',
            'and',
            'or',
            'not',
          },
        );
      case CodeLanguage.go:
        return _highlightGeneric(
          code,
          tokens,
          base,
          commentPrefix: '//',
          keywords: const {
            'package',
            'import',
            'func',
            'return',
            'if',
            'else',
            'for',
            'range',
            'var',
            'const',
            'type',
            'struct',
            'map',
            'true',
            'false',
            'nil',
            'err',
          },
        );
      case CodeLanguage.rust:
        return _highlightGeneric(
          code,
          tokens,
          base,
          commentPrefix: '//',
          keywords: const {
            'fn',
            'let',
            'mut',
            'if',
            'else',
            'for',
            'in',
            'match',
            'return',
            'use',
            'pub',
            'struct',
            'enum',
            'impl',
            'true',
            'false',
            'Some',
            'None',
            'Ok',
            'Err',
          },
        );
      case CodeLanguage.javascript:
        return _highlightGeneric(
          code,
          tokens,
          base,
          commentPrefix: '//',
          keywords: const {
            'const',
            'let',
            'var',
            'function',
            'return',
            'if',
            'else',
            'for',
            'while',
            'async',
            'await',
            'try',
            'catch',
            'true',
            'false',
            'null',
            'undefined',
            'new',
          },
        );
      case CodeLanguage.xml:
        return _highlightXml(code, tokens, base);
      case CodeLanguage.plain:
        return TextSpan(text: code, style: base);
    }
  }

  static TextSpan _highlightJson(
    String code,
    StudioTheme t,
    TextStyle base,
  ) {
    final rx = RegExp(
      r'("(?:\\.|[^"\\])*")\s*:|("(?:\\.|[^"\\])*")|\b(true|false)\b|\b(null)\b|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|([\{\}\[\],:])',
    );
    return _tokenizeRegex(code, base, rx, (m) {
      if (m.group(1) != null) {
        return [
          TextSpan(text: m.group(1), style: base.copyWith(color: t.syntaxProperty)),
          TextSpan(
            text: m.group(0)!.substring(m.group(1)!.length),
            style: base.copyWith(color: t.syntaxPunctuation),
          ),
        ];
      }
      if (m.group(2) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxString))];
      }
      if (m.group(3) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxBoolean))];
      }
      if (m.group(4) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxNull))];
      }
      if (m.group(5) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxNumber))];
      }
      return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxPunctuation))];
    });
  }

  static TextSpan _highlightXml(
    String code,
    StudioTheme t,
    TextStyle base,
  ) {
    final rx = RegExp(r'(<!--[\s\S]*?-->)|(<\/?[A-Za-z0-9:_-]+)|(\/?>)|("(?:\\.|[^"\\])*")|([A-Za-z0-9:_-]+)(?==)');
    return _tokenizeRegex(code, base, rx, (m) {
      if (m.group(1) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxComment))];
      }
      if (m.group(2) != null || m.group(3) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxKeyword))];
      }
      if (m.group(4) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxString))];
      }
      return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxAttribute))];
    });
  }

  static TextSpan _highlightGeneric(
    String code,
    StudioTheme t,
    TextStyle base, {
    required String commentPrefix,
    required Set<String> keywords,
    bool highlightVars = false,
  }) {
    final escComment = RegExp.escape(commentPrefix);
    final rx = RegExp(
      '($escComment[^\\n]*)|("(?:\\\\.|[^"\\\\])*"|\'(?:\\\\.|[^\'\\\\])*\'|`[^`]*`)|(\\\$[A-Za-z0-9_]+)|(\\{\\{[^}]+\\}\\})|\\b([A-Za-z_][A-Za-z0-9_]*)\\b|\\b(-?\\d+(?:\\.\\d+)?)\\b',
    );
    return _tokenizeRegex(code, base, rx, (m) {
      if (m.group(1) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxComment))];
      }
      if (m.group(2) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxString))];
      }
      if (m.group(3) != null && highlightVars) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxVariable))];
      }
      if (m.group(4) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxVariable))];
      }
      final ident = m.group(5);
      if (ident != null) {
        if (ident == 'true' || ident == 'false') {
          return [TextSpan(text: ident, style: base.copyWith(color: t.syntaxBoolean))];
        }
        if (ident == 'null' || ident == 'nil' || ident == 'None') {
          return [TextSpan(text: ident, style: base.copyWith(color: t.syntaxNull))];
        }
        if (keywords.contains(ident)) {
          return [TextSpan(text: ident, style: base.copyWith(color: t.syntaxKeyword))];
        }
        return [TextSpan(text: ident, style: base)];
      }
      if (m.group(6) != null) {
        return [TextSpan(text: m.group(0), style: base.copyWith(color: t.syntaxNumber))];
      }
      return [TextSpan(text: m.group(0), style: base)];
    });
  }

  static TextSpan _tokenizeRegex(
    String code,
    TextStyle base,
    RegExp rx,
    List<TextSpan> Function(RegExpMatch) builder,
  ) {
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in rx.allMatches(code)) {
      if (m.start > last) {
        spans.add(TextSpan(text: code.substring(last, m.start), style: base));
      }
      spans.addAll(builder(m));
      last = m.end;
    }
    if (last < code.length) {
      spans.add(TextSpan(text: code.substring(last), style: base));
    }
    return TextSpan(style: base, children: spans);
  }
}

/// TextEditingController that syntax-highlights its contents or `{{envVar}}` tokens inline.
class SyntaxTextEditingController extends TextEditingController {
  CodeLanguage language;
  StudioTheme tokens;
  bool highlightEnvOnly;

  SyntaxTextEditingController({
    super.text,
    this.language = CodeLanguage.plain,
    this.tokens = StudioTheme.defaultDark,
    this.highlightEnvOnly = false,
  });

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? tokens.monoStyle;
    if (highlightEnvOnly) {
      return SyntaxHighlighter._tokenizeRegex(
        text,
        base,
        RegExp(r'(\{\{\s*[A-Za-z0-9_.-]+\s*\}\})'),
        (m) => [
          TextSpan(
            text: m.group(0),
            style: base.copyWith(
              color: tokens.primaryHover,
              fontWeight: FontWeight.w600,
              backgroundColor: tokens.primary.withAlpha(35),
            ),
          ),
        ],
      );
    }
    return SyntaxHighlighter.highlight(text, language, tokens, baseStyle: base);
  }
}
