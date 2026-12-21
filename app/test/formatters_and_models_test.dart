import 'package:flutter_test/flutter_test.dart';

import 'package:veyak/bridge/models.dart';
import 'package:veyak/theme/studio_theme.dart';
import 'package:veyak/utils/formatters.dart';
import 'package:veyak/utils/request_helpers.dart';
import 'package:veyak/utils/theme_import.dart';

void main() {
  group('Theme hex parsing', () {
    test('parses #RRGGBB and #RRGGBBAA hex colors', () {
      expect(parseHexColor('#0D1117').value, 0xFF0D1117);
      expect(parseHexColor('#8B5CF6').value, 0xFF8B5CF6);
      expect(parseHexColor('#FF000080').value, 0x80FF0000);
      expect(parseHexColor('#FFF').value, 0xFFFFFFFF);
    });
  });

  group('Formatters and URL query sync', () {
    test('formats bytes and durations accurately', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2.0 KB');
      expect(formatDuration(450), '450 ms');
      expect(formatDuration(1500), '1.50 s');
    });

    test('interpolates environment variables cleanly', () {
      final result = interpolateVariables(
        'https://{{host}}/v1/{{version}}',
        {'host': 'api.veyak.dev', 'version': '2026'},
      );
      expect(result, 'https://api.veyak.dev/v1/2026');
    });

    test('extracts and syncs URL query params preserving variables', () {
      final rows = extractQueryParamsFromUrl(
        'https://example.com/search?q={{query}}&page=2',
      );
      expect(rows.length, 2);
      expect(rows[0].key, 'q');
      expect(rows[0].value, '{{query}}');
      expect(rows[1].key, 'page');
      expect(rows[1].value, '2');

      final rebuilt = syncParamsIntoUrl('https://example.com/search', rows);
      expect(rebuilt, 'https://example.com/search?q={{query}}&page=2');
    });
  });

  group('GraphQL document parser and generator', () {
    test('parses named operations and generates query skeleton', () {
      final ops = parseGraphQlOperations('''
        query GetUser(\$id: ID!) { user(id: \$id) { id name } }
        mutation UpdateUser { ok }
      ''');
      expect(ops.length, 2);
      expect(ops[0].type, 'query');
      expect(ops[0].name, 'GetUser');
      expect(ops[1].type, 'mutation');
      expect(ops[1].name, 'UpdateUser');

      const schema = GraphQlSchema(
        queryType: 'Query',
        types: [
          GraphQlSchemaType(
            name: 'User',
            kind: 'OBJECT',
            fields: [
              GraphQlField(
                name: 'id',
                typeRef: GraphQlTypeRef(kind: 'SCALAR', name: 'ID'),
                args: [],
                isDeprecated: false,
              ),
              GraphQlField(
                name: 'email',
                typeRef: GraphQlTypeRef(kind: 'SCALAR', name: 'String'),
                args: [],
                isDeprecated: false,
              ),
            ],
            inputFields: [],
            enumValues: [],
          ),
        ],
      );

      final generated = generateGraphQlOperation(
        field: const GraphQlField(
          name: 'user',
          typeRef: GraphQlTypeRef(kind: 'OBJECT', name: 'User'),
          args: [
            GraphQlArg(
              name: 'id',
              typeRef: GraphQlTypeRef(
                kind: 'NON_NULL',
                ofType: GraphQlTypeRef(kind: 'SCALAR', name: 'ID'),
              ),
            ),
          ],
          isDeprecated: false,
        ),
        opType: GraphQlRequestType.query,
        schema: schema,
      );
      expect(generated.operationName, 'GetUser');
      expect(generated.query, contains('query GetUser(\$id: ID!)'));
      expect(generated.query, contains('email'));
      expect(generated.variables, contains('"id": ""'));
    });
  });

  group('Code snippet generation', () {
    test('generates interpolated cURL snippet', () {
      final req = blankRestRequest();
      final updated = withRequestUrl(req, 'https://{{base}}/ping');
      final curl = generateCodeSnippet(
        updated,
        {'base': 'localhost:8080'},
        SnippetTarget.curl,
      );
      expect(curl, contains("curl -X GET 'https://localhost:8080/ping'"));
    });
  });

  group('Theme file parsing', () {
    test('parses a full YAML theme document', () {
      final theme = parseThemeContent('''
id: ocean-dark
name: Ocean Dark
author: veyak
variant: dark
tags: [dark, blue]
tokens:
  ui:
    colorBg: "#0A1020"
    colorPrimary: "#22D3EE"
  syntax:
    keyword: "#C678DD"
''');
      expect(theme.id, 'ocean-dark');
      expect(theme.name, 'Ocean Dark');
      expect(theme.variant, ThemeVariant.dark);
      expect(theme.tags, contains('blue'));
      expect(theme.tokens.ui.colorBg, '#0A1020');
      expect(theme.tokens.ui.colorPrimary, '#22D3EE');
      expect(theme.tokens.syntax.keyword, '#C678DD');
      // Missing keys fall back to the built-in dark defaults.
      expect(theme.tokens.ui.colorPanel, '#161B22');
      expect(theme.tokens.syntax.comment, '#8B949E');
      expect(theme.isBuiltin, isFalse);
    });

    test('parses JSON theme documents and light variant', () {
      final theme = parseThemeContent(
        '{"id": "paper", "name": "Paper", "variant": "light"}',
      );
      expect(theme.id, 'paper');
      expect(theme.variant, ThemeVariant.light);
    });

    test('rejects documents without an id', () {
      expect(
        () => parseThemeContent('name: No Id'),
        throwsFormatException,
      );
    });
  });
}
