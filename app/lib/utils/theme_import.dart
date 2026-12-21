import 'dart:convert';

import 'package:yaml/yaml.dart';

import '../bridge/models.dart';

/// Built-in dark theme defaults, mirroring `Default for Theme` in
/// `veyak-models` — kept Dart-side so parsing works without the bridge.
const _defaultUi = (
  colorBg: '#0D1117',
  colorPanel: '#161B22',
  colorPanelRaised: '#1C2129',
  colorBorder: '#30363D',
  colorBorderMuted: '#21262D',
  colorTextPrimary: '#F0F6FC',
  colorTextSecondary: '#9198A1',
  colorTextMuted: '#656C76',
  colorPrimary: '#8B5CF6',
  colorPrimaryHover: '#9D74F8',
  colorSecondary: '#3B82F6',
  colorSuccess: '#10B981',
  colorError: '#EF4444',
  colorWarning: '#F59E0B',
  methodGet: '#2EA043',
  methodPost: '#388BFD',
  methodPut: '#F7681D',
  methodDelete: '#FF445E',
  methodPatch: '#FFB833',
  methodQuery: '#9D74F8',
  methodWs: '#792DFF',
  methodGrpc: '#9D74F8',
  methodGraphql: '#E30372',
  radiusMd: '8px',
  radiusLg: '10px',
);

const _defaultSyntax = (
  comment: '#8B949E',
  property: '#79C0FF',
  string: '#7EE787',
  number: '#D2A8FF',
  null_: '#FFAB70',
  function: '#FFAB70',
  variable: '#FFAB70',
  attribute: '#FFAB70',
  className: '#FFAB70',
  boolean: '#FFAB70',
  keyword: '#FF7B72',
  punctuation: '#C9D1D9',
  operator_: '#F2CC60',
);

/// Parses a Veyak theme document (YAML or JSON) into a [Theme] model so it
/// can be installed locally via `saveTheme` — no theme registry required.
///
/// Missing keys fall back to the built-in dark theme defaults.
Theme parseThemeContent(String content) {
  final Map<String, dynamic> map;
  final trimmed = content.trim();
  if (trimmed.startsWith('{')) {
    map = (jsonDecode(trimmed) as Map).cast<String, dynamic>();
  } else {
    final doc = loadYaml(trimmed);
    if (doc is! YamlMap) {
      throw const FormatException('Theme file must be a YAML/JSON object');
    }
    map = _yamlToMap(doc);
  }

  final tokens = (map['tokens'] as Map?)?.cast<String, dynamic>() ?? const {};
  final ui = (tokens['ui'] as Map?)?.cast<String, dynamic>() ?? const {};
  final syntax =
      (tokens['syntax'] as Map?)?.cast<String, dynamic>() ?? const {};

  String str(Map<String, dynamic> m, String key, String fallback) {
    final v = m[key];
    return v is String && v.isNotEmpty ? v : fallback;
  }

  final id = str(map, 'id', '');
  if (id.isEmpty) {
    throw const FormatException('Theme file is missing the required "id"');
  }

  final variantRaw = (map['variant'] as String?)?.toLowerCase();

  return Theme(
    schema: str(map, '\$schema',
        'https://veyak.iamdhakrey.dev/schemas/themes/1.0.0.json'),
    id: id,
    name: str(map, 'name', id),
    version: str(map, 'version', '1.0.0'),
    description: str(map, 'description', ''),
    author: str(map, 'author', ''),
    repository: str(map, 'repository', ''),
    license: str(map, 'license', ''),
    tags: [
      for (final t in (map['tags'] as List?) ?? const [])
        if (t is String) t,
    ],
    variant:
        variantRaw == 'light' ? ThemeVariant.light : ThemeVariant.dark,
    isBuiltin: false,
    tokens: ThemeTokens(
      ui: ThemeUI(
        colorBg: str(ui, 'colorBg', _defaultUi.colorBg),
        colorPanel: str(ui, 'colorPanel', _defaultUi.colorPanel),
        colorPanelRaised:
            str(ui, 'colorPanelRaised', _defaultUi.colorPanelRaised),
        colorBorder: str(ui, 'colorBorder', _defaultUi.colorBorder),
        colorBorderMuted:
            str(ui, 'colorBorderMuted', _defaultUi.colorBorderMuted),
        colorTextPrimary:
            str(ui, 'colorTextPrimary', _defaultUi.colorTextPrimary),
        colorTextSecondary:
            str(ui, 'colorTextSecondary', _defaultUi.colorTextSecondary),
        colorTextMuted:
            str(ui, 'colorTextMuted', _defaultUi.colorTextMuted),
        colorPrimary: str(ui, 'colorPrimary', _defaultUi.colorPrimary),
        colorPrimaryHover:
            str(ui, 'colorPrimaryHover', _defaultUi.colorPrimaryHover),
        colorSecondary:
            str(ui, 'colorSecondary', _defaultUi.colorSecondary),
        colorSuccess: str(ui, 'colorSuccess', _defaultUi.colorSuccess),
        colorError: str(ui, 'colorError', _defaultUi.colorError),
        colorWarning: str(ui, 'colorWarning', _defaultUi.colorWarning),
        methodGet: str(ui, 'methodGet', _defaultUi.methodGet),
        methodPost: str(ui, 'methodPost', _defaultUi.methodPost),
        methodPut: str(ui, 'methodPut', _defaultUi.methodPut),
        methodDelete: str(ui, 'methodDelete', _defaultUi.methodDelete),
        methodPatch: str(ui, 'methodPatch', _defaultUi.methodPatch),
        methodQuery: str(ui, 'methodQuery', _defaultUi.methodQuery),
        methodWs: str(ui, 'methodWs', _defaultUi.methodWs),
        methodGrpc: str(ui, 'methodGrpc', _defaultUi.methodGrpc),
        methodGraphql:
            str(ui, 'methodGraphql', _defaultUi.methodGraphql),
        radiusMd: str(ui, 'radiusMd', _defaultUi.radiusMd),
        radiusLg: str(ui, 'radiusLg', _defaultUi.radiusLg),
      ),
      syntax: ThemeSyntax(
        comment: str(syntax, 'comment', _defaultSyntax.comment),
        property: str(syntax, 'property', _defaultSyntax.property),
        string: str(syntax, 'string', _defaultSyntax.string),
        number: str(syntax, 'number', _defaultSyntax.number),
        null_: str(syntax, 'null', _defaultSyntax.null_),
        function: str(syntax, 'function', _defaultSyntax.function),
        variable: str(syntax, 'variable', _defaultSyntax.variable),
        attribute: str(syntax, 'attribute', _defaultSyntax.attribute),
        className: str(syntax, 'className', _defaultSyntax.className),
        boolean: str(syntax, 'boolean', _defaultSyntax.boolean),
        keyword: str(syntax, 'keyword', _defaultSyntax.keyword),
        punctuation:
            str(syntax, 'punctuation', _defaultSyntax.punctuation),
        operator_: str(syntax, 'operator', _defaultSyntax.operator_),
      ),
    ),
  );
}

Map<String, dynamic> _yamlToMap(YamlMap map) {
  return {
    for (final entry in map.entries)
      if (entry.key is String)
        entry.key as String: _yamlValue(entry.value),
  };
}

Object? _yamlValue(Object? value) {
  if (value is YamlMap) return _yamlToMap(value);
  if (value is YamlList) return [for (final v in value) _yamlValue(v)];
  return value;
}
