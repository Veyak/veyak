import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';
import 'auth_editor.dart';
import 'code_editor.dart';
import 'graphql_insert_modal.dart';
import 'key_value_table.dart';

void _openInsertModal(BuildContext context) {
  final varta = context.read<VartaStore>();
  final tab = varta.activeTab;
  if (tab == null) return;
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => GraphQlInsertModal(tab: tab, onClose: () => entry.remove()),
  );
  Overlay.of(context).insert(entry);
}

enum _GqlSection { query, variables, headers, auth }

/// Fresh Studio GraphQL request panel.
class GraphQlRequestPanel extends StatefulWidget {
  final RequestTabState tab;
  const GraphQlRequestPanel({super.key, required this.tab});

  @override
  State<GraphQlRequestPanel> createState() => _GraphQlRequestPanelState();
}

class _GraphQlRequestPanelState extends State<GraphQlRequestPanel> {
  _GqlSection _section = _GqlSection.query;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final varta = context.read<VartaStore>();
    final gql = (widget.tab.request as RequestItem_GraphQL).field0;

    void update(GraphQlRequest Function(GraphQlRequest) fn) {
      varta.updateActiveRequest(
        (current) =>
            RequestItem.graphQl(fn((current as RequestItem_GraphQL).field0)),
      );
    }

    return Container(
      decoration: BoxDecoration(color: t.panel),
      clipBehavior: Clip.hardEdge,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: StudioUnderlineTabs<_GqlSection>(
                    options: const [
                      (_GqlSection.query, 'Query'),
                      (_GqlSection.variables, 'Variables'),
                      (_GqlSection.headers, 'Headers'),
                      (_GqlSection.auth, 'Auth'),
                    ],
                    selected: _section,
                    onSelect: (s) => setState(() => _section = s),
                  ),
                ),
                if (widget.tab.graphqlSchema != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: StudioButton(
                      label: 'Insert',
                      icon: CupertinoIcons.plus_square,
                      kind: StudioButtonKind.ghost,
                      compact: true,
                      onPressed: () => _openInsertModal(context),
                    ),
                  ),
                StudioButton(
                  label: widget.tab.graphqlSchemaLoading
                      ? 'Loading…'
                      : widget.tab.graphqlSchema == null
                          ? 'Load schema'
                          : 'Reload schema',
                  icon: CupertinoIcons.arrow_clockwise,
                  kind: StudioButtonKind.ghost,
                  compact: true,
                  busy: widget.tab.graphqlSchemaLoading,
                  onPressed: () => varta.loadGraphqlSchema(),
                ),
              ],
            ),
          ),
          Container(height: 1, color: t.borderMuted),
          Expanded(
            child: switch (_section) {
              _GqlSection.query => Padding(
                  padding: const EdgeInsets.all(12),
                  child: CodeEditor(
                    key: const ValueKey('gql_query'),
                    initialText: gql.query,
                    language: CodeLanguage.graphql,
                    expands: true,
                    hint: 'query {\n  \n}',
                    onChanged: (v) =>
                        update((r) => copyGraphQlRequest(r, query: v)),
                  ),
                ),
              _GqlSection.variables => Padding(
                  padding: const EdgeInsets.all(12),
                  child: CodeEditor(
                    key: const ValueKey('gql_vars'),
                    initialText: gql.variables,
                    language: CodeLanguage.json,
                    expands: true,
                    hint: '{ }',
                    onChanged: (v) =>
                        update((r) => copyGraphQlRequest(r, variables: v)),
                  ),
                ),
              _GqlSection.headers => SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: KeyValueEditor(
                    rows: gql.headers,
                    keyHint: 'header',
                    valueHint: 'value',
                    onChanged: (rows) =>
                        update((r) => copyGraphQlRequest(r, headers: rows)),
                  ),
                ),
              _GqlSection.auth => SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: AuthEditor(
                    auth: gql.auth,
                    onChanged: (a) =>
                        update((r) => copyGraphQlRequest(r, auth: a)),
                  ),
                ),
            },
          ),
        ],
      ),
    );
  }
}

/// Slide-in drawer listing the introspected schema types.
class GraphQlDocsDrawer extends StatelessWidget {
  final RequestTabState tab;
  final VoidCallback onClose;
  const GraphQlDocsDrawer({
    super.key,
    required this.tab,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final schema = tab.graphqlSchema;

    return Container(
      width: 340,
      decoration: BoxDecoration(
        color: t.panel,
        border: Border(left: BorderSide(color: t.borderMuted)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text('SCHEMA', style: t.sectionLabelStyle),
                ),
                StudioIconButton(
                  icon: CupertinoIcons.xmark,
                  size: 26,
                  onTap: onClose,
                ),
              ],
            ),
          ),
          Container(height: 1, color: t.borderMuted),
          Expanded(
            child: schema == null
                ? StudioPlaceholder(
                    icon: CupertinoIcons.doc_text,
                    title: tab.graphqlSchemaLoading
                        ? 'Loading schema…'
                        : 'No schema loaded',
                    subtitle: tab.graphqlSchemaLoading
                        ? null
                        : 'Load the schema to browse types.',
                  )
                : ListView(
                    padding: const EdgeInsets.all(10),
                    children: [
                      if (schema.queryType != null)
                        _RootTypeRow(label: 'Query', name: schema.queryType!),
                      if (schema.mutationType != null)
                        _RootTypeRow(
                            label: 'Mutation', name: schema.mutationType!),
                      if (schema.subscriptionType != null)
                        _RootTypeRow(
                            label: 'Subscription',
                            name: schema.subscriptionType!),
                      const SizedBox(height: 8),
                      for (final type in schema.types)
                        _SchemaTypeTile(type: type),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _RootTypeRow extends StatelessWidget {
  final String label;
  final String name;
  const _RootTypeRow({required this.label, required this.name});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: t.methodGraphql,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            name,
            style: t.monoStyle
                .copyWith(fontSize: 11.5, color: t.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SchemaTypeTile extends StatefulWidget {
  final GraphQlSchemaType type;
  const _SchemaTypeTile({required this.type});

  @override
  State<_SchemaTypeTile> createState() => _SchemaTypeTileState();
}

class _SchemaTypeTileState extends State<_SchemaTypeTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final type = widget.type;
    final detailCount = type.fields.isNotEmpty
        ? type.fields.length
        : type.inputFields.isNotEmpty
            ? type.inputFields.length
            : type.enumValues.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      decoration: BoxDecoration(
        color: t.bg,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(9),
              child: Row(
                children: [
                  Icon(
                    _expanded
                        ? CupertinoIcons.chevron_down
                        : CupertinoIcons.chevron_right,
                    size: 10,
                    color: t.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      type.name,
                      style: t.monoStyle.copyWith(
                        fontSize: 11.5,
                        color: t.syntaxClassName,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${type.kind}${detailCount > 0 ? ' · $detailCount' : ''}',
                    style: TextStyle(color: t.textMuted, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            if (type.description != null && type.description!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Text(
                  type.description!,
                  style:
                      TextStyle(color: t.textSecondary, fontSize: 11),
                ),
              ),
            for (final f in type.fields)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 12, 6),
                child: StudioSelectableText.rich(
                  TextSpan(
                    style: t.monoStyle.copyWith(fontSize: 11),
                    children: [
                      TextSpan(
                        text: f.name,
                        style: TextStyle(color: t.syntaxProperty),
                      ),
                      TextSpan(
                        text: ': ${formatGraphQlTypeRef(f.typeRef)}',
                        style: TextStyle(color: t.syntaxClassName),
                      ),
                    ],
                  ),
                ),
              ),
            for (final v in type.enumValues)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 12, 6),
                child: Text(
                  v.name,
                  style: t.monoStyle
                      .copyWith(fontSize: 11, color: t.syntaxString),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
