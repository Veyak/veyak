import 'dart:convert';

import '../bridge/models.dart';
import 'request_helpers.dart';

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String formatDuration(int ms) {
  if (ms < 1000) return '$ms ms';
  return '${(ms / 1000).toStringAsFixed(2)} s';
}

String formatTimestampHms(String iso) {
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso;
  final h = dt.hour.toString().padLeft(2, '0');
  final m = dt.minute.toString().padLeft(2, '0');
  final s = dt.second.toString().padLeft(2, '0');
  return '$h:$m:$s';
}

String tryPrettyJson(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return raw;
  try {
    final decoded = jsonDecode(trimmed);
    return const JsonEncoder.withIndent('  ').convert(decoded);
  } catch (_) {
    return raw;
  }
}

bool isJsonLike(String raw) {
  final t = raw.trim();
  return (t.startsWith('{') && t.endsWith('}')) ||
      (t.startsWith('[') && t.endsWith(']'));
}

/// Replaces `{{key}}` placeholders with enabled environment variable values.
String interpolateVariables(String input, Map<String, String> vars) {
  if (!input.contains('{{')) return input;
  return input.replaceAllMapped(RegExp(r'\{\{\s*([A-Za-z0-9_.-]+)\s*\}\}'), (m) {
    final key = m.group(1)!;
    return vars[key] ?? m.group(0)!;
  });
}

/// Extracts query parameters from a URL string without breaking `{{var}}` expressions.
List<KeyValueRow> extractQueryParamsFromUrl(String url, [List<KeyValueRow>? existing]) {
  final qIdx = url.indexOf('?');
  if (qIdx == -1) return const [];
  final query = url.substring(qIdx + 1);
  if (query.isEmpty) return const [];
  final parts = query.split('&');
  final out = <KeyValueRow>[];
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i];
    if (part.isEmpty) continue;
    final eq = part.indexOf('=');
    final k = eq == -1 ? _safeDecode(part) : _safeDecode(part.substring(0, eq));
    final v = eq == -1 ? '' : _safeDecode(part.substring(eq + 1));
    final matchExisting = existing != null && i < existing.length ? existing[i].id : null;
    out.add(KeyValueRow(
      id: matchExisting ?? newLocalId('p'),
      key: k,
      value: v,
      enabled: true,
    ));
  }
  return out;
}

String _safeDecode(String s) {
  try {
    return Uri.decodeQueryComponent(s);
  } catch (_) {
    return s;
  }
}

/// Rebuilds the URL's query string from enabled rows, preserving disabled rows cleanly.
String syncParamsIntoUrl(String url, List<KeyValueRow> params) {
  final qIdx = url.indexOf('?');
  final base = qIdx == -1 ? url : url.substring(0, qIdx);
  final active = params.where((p) => p.enabled && p.key.isNotEmpty).toList();
  if (active.isEmpty) return base;
  final pairs = active.map((p) {
    final k = p.key.contains('{{') ? p.key : Uri.encodeQueryComponent(p.key);
    final v = p.value.contains('{{') ? p.value : Uri.encodeQueryComponent(p.value);
    return '$k=$v';
  }).join('&');
  return '$base?$pairs';
}

// ---------------------------------------------------------------------------
// GraphQL Type Formatting & Operation Generation (matching queryGenerator.ts)
// ---------------------------------------------------------------------------

class ParsedGraphQlOp {
  final String type; // query | mutation | subscription
  final String name;
  const ParsedGraphQlOp({required this.type, required this.name});
}

class GeneratedGraphQlOp {
  final String query;
  final String variables;
  final String operationName;
  final GraphQlRequestType operationType;

  const GeneratedGraphQlOp({
    required this.query,
    required this.variables,
    required this.operationName,
    required this.operationType,
  });
}

List<ParsedGraphQlOp> parseGraphQlOperations(String queryText) {
  if (queryText.trim().isEmpty) return const [];
  final rx = RegExp(r'(?:^|\s)(query|mutation|subscription)\s+([A-Za-z0-9_]+)');
  return rx
      .allMatches(queryText)
      .map((m) => ParsedGraphQlOp(type: m.group(1)!, name: m.group(2)!))
      .toList();
}

String formatGraphQlTypeRef(GraphQlTypeRef? ref) {
  if (ref == null) return 'Unknown';
  if (ref.kind == 'NON_NULL') return '${formatGraphQlTypeRef(ref.ofType)}!';
  if (ref.kind == 'LIST') return '[${formatGraphQlTypeRef(ref.ofType)}]';
  return ref.name ?? 'Unknown';
}

String namedGraphQlType(GraphQlTypeRef? ref) {
  if (ref == null) return '';
  if (ref.ofType != null) return namedGraphQlType(ref.ofType);
  return ref.name ?? '';
}

const _builtinScalars = {'String', 'Int', 'Float', 'Boolean', 'ID'};

bool _isScalarOrEnum(String typeName, GraphQlSchema? schema) {
  if (_builtinScalars.contains(typeName)) return true;
  if (schema == null) return false;
  for (final t in schema.types) {
    if (t.name == typeName) {
      return t.kind == 'SCALAR' || t.kind == 'ENUM';
    }
  }
  return false;
}

String _toPascalCase(String raw) {
  return raw
      .replaceAll(RegExp(r'[-_]'), ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join();
}

String _generateSelectionSet(
  String typeName,
  GraphQlSchema? schema, {
  String indent = '    ',
  int depth = 0,
  int maxDepth = 2,
}) {
  if (depth >= maxDepth || schema == null) return '';
  GraphQlSchemaType? type;
  for (final t in schema.types) {
    if (t.name == typeName) {
      type = t;
      break;
    }
  }
  if (type == null || type.fields.isEmpty) return '';

  final scalarLines = <String>[];
  final objectFields = <({String name, String target})>[];

  for (final field in type.fields) {
    if (field.isDeprecated) continue;
    final target = namedGraphQlType(field.typeRef);
    if (_isScalarOrEnum(target, schema)) {
      scalarLines.add('$indent${field.name}');
    } else if (depth + 1 < maxDepth && objectFields.length < 2) {
      objectFields.add((name: field.name, target: target));
    }
    if (scalarLines.length >= 6) break;
  }

  final parentIndent = indent.length >= 2 ? indent.substring(2) : '';
  if (scalarLines.isEmpty && objectFields.isNotEmpty) {
    final first = objectFields.first;
    final sub = _generateSelectionSet(
      first.target,
      schema,
      indent: '$indent  ',
      depth: depth + 1,
      maxDepth: maxDepth,
    );
    if (sub.isNotEmpty) {
      return '{\n$indent${first.name} $sub\n$parentIndent}';
    }
  }

  if (scalarLines.isEmpty) {
    final fallback = type.fields.first;
    return '{\n$indent${fallback.name}\n$parentIndent}';
  }

  return '{\n${scalarLines.join('\n')}\n$parentIndent}';
}

dynamic _defaultArgValue(GraphQlArg arg) {
  final isList =
      arg.typeRef.kind == 'LIST' || arg.typeRef.ofType?.kind == 'LIST';
  if (isList) return <dynamic>[];
  switch (namedGraphQlType(arg.typeRef)) {
    case 'Int':
      return 1;
    case 'Float':
      return 1.0;
    case 'Boolean':
      return true;
    case 'ID':
    case 'String':
      return '';
    default:
      return <String, dynamic>{};
  }
}

GeneratedGraphQlOp generateGraphQlOperation({
  required GraphQlField field,
  required GraphQlRequestType opType,
  required GraphQlSchema? schema,
}) {
  final opKeyword = switch (opType) {
    GraphQlRequestType.query => 'query',
    GraphQlRequestType.mutation => 'mutation',
    GraphQlRequestType.subscription => 'subscription',
  };
  final prefix = switch (opType) {
    GraphQlRequestType.query => 'Get',
    GraphQlRequestType.mutation => 'Mutate',
    GraphQlRequestType.subscription => 'On',
  };
  final opName = '$prefix${_toPascalCase(field.name)}';

  final varDecls = <String>[];
  final argMappings = <String>[];
  final varsObj = <String, dynamic>{};

  for (final arg in field.args) {
    final typeStr = formatGraphQlTypeRef(arg.typeRef);
    varDecls.add('\$${arg.name}: $typeStr');
    argMappings.add('${arg.name}: \$${arg.name}');
    varsObj[arg.name] = _defaultArgValue(arg);
  }

  final varHeader = varDecls.isEmpty ? '' : '(${varDecls.join(', ')})';
  final fieldArgs = argMappings.isEmpty ? '' : '(${argMappings.join(', ')})';

  final returnTypeName = namedGraphQlType(field.typeRef);
  var selectionSet = '';
  if (!_isScalarOrEnum(returnTypeName, schema)) {
    final sel = _generateSelectionSet(returnTypeName, schema);
    if (sel.isNotEmpty) selectionSet = ' $sel';
  }

  final query = '$opKeyword $opName$varHeader {\n  ${field.name}$fieldArgs$selectionSet\n}\n';
  final variables = varsObj.isEmpty
      ? '{}'
      : const JsonEncoder.withIndent('  ').convert(varsObj);

  return GeneratedGraphQlOp(
    query: query,
    variables: variables,
    operationName: opName,
    operationType: opType,
  );
}

// ---------------------------------------------------------------------------
// Code Snippet Generation (cURL, Python, JavaScript, Go, Rust)
// ---------------------------------------------------------------------------

enum SnippetTarget { curl, pythonRequests, jsFetch, goNetHttp, rustReqwest }

String generateCodeSnippet(
  RequestItem item,
  Map<String, String> envVars,
  SnippetTarget target,
) {
  switch (item) {
    case RequestItem_Http(:final field0):
      return _httpSnippet(field0, envVars, target);
    case RequestItem_GraphQL(:final field0):
      final payload = jsonEncode({
        'query': field0.query,
        if (field0.variables.trim().isNotEmpty)
          'variables': _tryDecode(field0.variables),
        if (field0.operationName != null && field0.operationName!.isNotEmpty)
          'operationName': field0.operationName,
      });
      final synth = copyApiRequest(
        ApiRequest(
          id: field0.id,
          collectionId: field0.collectionId,
          folderId: field0.folderId,
          sortOrder: field0.sortOrder,
          name: field0.name,
          method: HttpMethod.post,
          url: field0.url,
          params: const [],
          headers: [
            const KeyValueRow(
              id: 'ct',
              key: 'Content-Type',
              value: 'application/json',
              enabled: true,
            ),
            ...field0.headers,
          ],
          cookies: const [],
          auth: field0.auth,
          body: RequestBody(mode: BodyMode.json, raw: payload),
        ),
      );
      return _httpSnippet(synth, envVars, target);
    case RequestItem_Grpc(:final field0):
      final url = interpolateVariables(field0.url, envVars);
      final body = interpolateVariables(field0.message, envVars).trim();
      return 'grpcurl -d \'${body.isEmpty ? '{}' : body}\' '
          '${url.isEmpty ? 'localhost:50051' : url} '
          '${field0.service}/${field0.method}';
  }
}

dynamic _tryDecode(String raw) {
  try {
    return jsonDecode(raw);
  } catch (_) {
    return raw;
  }
}

String _httpSnippet(
  ApiRequest req,
  Map<String, String> envVars,
  SnippetTarget target,
) {
  final method = httpMethodLabel(req.method);
  final rawUrl = interpolateVariables(req.url, envVars);
  final url = rawUrl.isEmpty ? 'https://api.example.com' : rawUrl;
  final headers = <String, String>{};
  for (final h in req.headers) {
    if (h.enabled && h.key.trim().isNotEmpty) {
      headers[h.key] = interpolateVariables(h.value, envVars);
    }
  }
  switch (req.auth.authType) {
    case AuthType.bearer:
      final tok = interpolateVariables(req.auth.bearer?.token ?? '', envVars);
      if (tok.isNotEmpty) headers['Authorization'] = 'Bearer $tok';
    case AuthType.basic:
      final u = interpolateVariables(req.auth.basic?.username ?? '', envVars);
      final p = interpolateVariables(req.auth.basic?.password ?? '', envVars);
      final enc = base64Encode(utf8.encode('$u:$p'));
      headers['Authorization'] = 'Basic $enc';
    case AuthType.apiKey:
      final ak = req.auth.apiKey;
      if (ak != null && ak.addTo == ApiKeyTarget.header && ak.key.isNotEmpty) {
        headers[ak.key] = interpolateVariables(ak.value, envVars);
      }
    case AuthType.none:
      break;
  }
  final bodyRaw = interpolateVariables(req.body.raw ?? '', envVars);
  final hasBody = req.body.mode != null && bodyRaw.trim().isNotEmpty;

  switch (target) {
    case SnippetTarget.curl:
      final buf = StringBuffer("curl -X $method '$url'");
      for (final e in headers.entries) {
        buf.write(" \\\n  -H '${e.key}: ${e.value}'");
      }
      if (hasBody) {
        final escaped = bodyRaw.replaceAll("'", "'\\''");
        buf.write(" \\\n  -d '$escaped'");
      }
      return buf.toString();
    case SnippetTarget.pythonRequests:
      final hdrJson = const JsonEncoder.withIndent('  ').convert(headers);
      final buf = StringBuffer("import requests\n\nurl = \"$url\"\nheaders = $hdrJson\n");
      if (hasBody) {
        buf.writeln('data = """$bodyRaw"""');
        buf.writeln('response = requests.request("$method", url, headers=headers, data=data)');
      } else {
        buf.writeln('response = requests.request("$method", url, headers=headers)');
      }
      buf.write('print(response.status_code, response.text)');
      return buf.toString();
    case SnippetTarget.jsFetch:
      final hdrJson = const JsonEncoder.withIndent('  ').convert(headers);
      final buf = StringBuffer("const response = await fetch(\"$url\", {\n  method: \"$method\",\n  headers: $hdrJson,\n");
      if (hasBody) {
        buf.writeln('  body: ${jsonEncode(bodyRaw)},');
      }
      buf.write("});\nconst data = await response.text();\nconsole.log(response.status, data);");
      return buf.toString();
    case SnippetTarget.goNetHttp:
      final buf = StringBuffer('package main\n\nimport (\n  "fmt"\n  "io"\n  "net/http"\n');
      if (hasBody) buf.writeln('  "strings"');
      buf.writeln(')\n\nfunc main() {');
      if (hasBody) {
        buf.writeln('  payload := strings.NewReader(${jsonEncode(bodyRaw)})');
        buf.writeln('  req, _ := http.NewRequest("$method", "$url", payload)');
      } else {
        buf.writeln('  req, _ := http.NewRequest("$method", "$url", nil)');
      }
      for (final e in headers.entries) {
        buf.writeln('  req.Header.Add(${jsonEncode(e.key)}, ${jsonEncode(e.value)})');
      }
      buf.write('  res, _ := http.DefaultClient.Do(req)\n  defer res.Body.Close()\n  body, _ := io.ReadAll(res.Body)\n  fmt.Println(string(body))\n}');
      return buf.toString();
    case SnippetTarget.rustReqwest:
      final buf = StringBuffer('let client = reqwest::Client::new();\nlet res = client\n    .request(reqwest::Method::$method, "$url")\n');
      for (final e in headers.entries) {
        buf.writeln('    .header(${jsonEncode(e.key)}, ${jsonEncode(e.value)})');
      }
      if (hasBody) {
        buf.writeln('    .body(${jsonEncode(bodyRaw)})');
      }
      buf.write('    .send()\n    .await?;');
      return buf.toString();
  }
}
