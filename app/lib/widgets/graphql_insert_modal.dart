import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../ui/studio_ui.dart';
import '../utils/formatters.dart';
import '../utils/request_helpers.dart';
import '../utils/syntax_highlighter.dart';

/// Insert a generated query/mutation/subscription skeleton from the
/// introspected schema into the active GraphQL request.
class GraphQlInsertModal extends StatefulWidget {
  final RequestTabState tab;
  final VoidCallback onClose;

  const GraphQlInsertModal({
    super.key,
    required this.tab,
    required this.onClose,
  });

  @override
  State<GraphQlInsertModal> createState() => _GraphQlInsertModalState();
}

class _GraphQlInsertModalState extends State<GraphQlInsertModal> {
  GraphQlRequestType _opType = GraphQlRequestType.query;
  GraphQlField? _selected;
  bool _append = false;

  List<GraphQlField> _rootFields(GraphQlSchema schema) {
    final rootName = switch (_opType) {
      GraphQlRequestType.query => schema.queryType,
      GraphQlRequestType.mutation => schema.mutationType,
      GraphQlRequestType.subscription => schema.subscriptionType,
    };
    if (rootName == null) return const [];
    for (final type in schema.types) {
      if (type.name == rootName) return type.fields;
    }
    return const [];
  }

  void _insert() {
    final field = _selected;
    final schema = widget.tab.graphqlSchema;
    if (field == null) return;

    final generated = generateGraphQlOperation(
      field: field,
      opType: _opType,
      schema: schema,
    );

    final varta = context.read<VartaStore>();
    varta.updateActiveRequest((current) {
      final gql = (current as RequestItem_GraphQL).field0;
      final query = _append && gql.query.trim().isNotEmpty
          ? '${gql.query.trimRight()}\n\n${generated.query}'
          : generated.query;
      final variables = _append && gql.variables.trim().isNotEmpty
          ? gql.variables
          : generated.variables;
      return RequestItem.graphQl(copyGraphQlRequest(
        gql,
        query: query,
        variables: variables,
        operationName: generated.operationName,
        requestType: _opType,
      ));
    });
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final schema = widget.tab.graphqlSchema;
    final fields = schema == null ? const <GraphQlField>[] : _rootFields(schema);

    final preview = _selected == null
        ? ''
        : generateGraphQlOperation(
            field: _selected!,
            opType: _opType,
            schema: schema,
          ).query;

    return StudioModal(
      title: 'Insert operation from schema',
      width: 680,
      height: 520,
      onClose: widget.onClose,
      actions: [
        StudioButton(
          label: 'Cancel',
          kind: StudioButtonKind.ghost,
          compact: true,
          onPressed: widget.onClose,
        ),
        const SizedBox(width: 8),
        StudioButton(
          label: _append ? 'Append to query' : 'Replace query',
          kind: StudioButtonKind.primary,
          compact: true,
          onPressed: _selected == null ? null : _insert,
        ),
      ],
      child: SizedBox(
        height: 420,
        child: schema == null
            ? const StudioPlaceholder(
                icon: CupertinoIcons.doc_text,
                title: 'No schema loaded',
                subtitle: 'Load the schema first to generate operations.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      StudioSegmented<GraphQlRequestType>(
                        options: const [
                          (GraphQlRequestType.query, 'Query'),
                          (GraphQlRequestType.mutation, 'Mutation'),
                          (GraphQlRequestType.subscription, 'Subscription'),
                        ],
                        selected: _opType,
                        onSelect: (v) => setState(() {
                          _opType = v;
                          _selected = null;
                        }),
                      ),
                      const Spacer(),
                      StudioChip(
                        label: _append ? 'Append' : 'Replace',
                        selected: _append,
                        onTap: () => setState(() => _append = !_append),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Field list
                        Expanded(
                          flex: 2,
                          child: Container(
                            decoration: BoxDecoration(
                              color: t.bg,
                              borderRadius:
                                  BorderRadius.circular(t.radiusMd),
                              border: Border.all(color: t.borderMuted),
                            ),
                            child: fields.isEmpty
                                ? const StudioPlaceholder(
                                    icon: CupertinoIcons.list_bullet,
                                    title: 'No root fields',
                                  )
                                : ListView(
                                    padding: const EdgeInsets.all(4),
                                    children: [
                                      for (final f in fields)
                                        _FieldTile(
                                          field: f,
                                          selected: _selected == f,
                                          onTap: () => setState(
                                              () => _selected = f),
                                        ),
                                    ],
                                  ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Preview
                        Expanded(
                          flex: 3,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: t.bg,
                              borderRadius:
                                  BorderRadius.circular(t.radiusMd),
                              border: Border.all(color: t.borderMuted),
                            ),
                            child: _selected == null
                                ? const StudioPlaceholder(
                                    icon: CupertinoIcons.cursor_rays,
                                    title: 'Select a field',
                                  )
                                : SingleChildScrollView(
                                    child: StudioSelectableText.rich(
                                      SyntaxHighlighter.highlight(
                                        preview,
                                        CodeLanguage.graphql,
                                        t,
                                        baseStyle: t.monoStyle
                                            .copyWith(fontSize: 11.5),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _FieldTile extends StatefulWidget {
  final GraphQlField field;
  final bool selected;
  final VoidCallback onTap;

  const _FieldTile({
    required this.field,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_FieldTile> createState() => _FieldTileState();
}

class _FieldTileState extends State<_FieldTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final f = widget.field;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 1),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: widget.selected
                ? t.primary.withAlpha(26)
                : _hover
                    ? t.panelRaised
                    : null,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text.rich(
                TextSpan(
                  style: t.monoStyle.copyWith(fontSize: 11.5),
                  children: [
                    TextSpan(
                      text: f.name,
                      style: TextStyle(
                        color: t.syntaxProperty,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text: ': ${formatGraphQlTypeRef(f.typeRef)}',
                      style: TextStyle(color: t.syntaxClassName),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (f.description != null && f.description!.isNotEmpty)
                Text(
                  f.description!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.textMuted, fontSize: 10.5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
