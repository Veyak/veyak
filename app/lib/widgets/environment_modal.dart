import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/varta_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Fresh Studio environment editor — environment list on the left,
/// variable grid on the right.
class EnvironmentModal extends StatefulWidget {
  const EnvironmentModal({super.key});

  @override
  State<EnvironmentModal> createState() => _EnvironmentModalState();
}

class _EnvironmentModalState extends State<EnvironmentModal> {
  String? _selectedEnvId;
  List<EnvironmentVariable>? _draft;
  bool _dirty = false;

  void _select(EnvironmentWithVariables env) {
    setState(() {
      _selectedEnvId = env.environment.id;
      _draft = [...env.variables];
      _dirty = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final ws = context.watch<WorkspaceStore>();
    final varta = context.read<VartaStore>();

    final selected = ws.environments
        .where((e) => e.environment.id == _selectedEnvId)
        .firstOrNull;
    // Resync draft if the store replaced the variables underneath us.
    if (selected != null && _draft == null) {
      _draft = [...selected.variables];
    }

    return StudioModal(
      title: 'Environments',
      width: 720,
      height: 520,
      onClose: () async {
        // Guard unsaved variable edits against backdrop-tap/X.
        if (_dirty) {
          final discard = await showStudioConfirm(
            context,
            title: 'Discard unsaved variables?',
            message:
                'You have unsaved variable changes that will be lost.',
            confirmLabel: 'Discard changes',
            destructive: true,
          );
          if (!discard) return;
        }
        varta.closeEnvEditor();
      },
      actions: [
        if (_dirty && selected != null)
          StudioButton(
            label: 'Save variables',
            kind: StudioButtonKind.primary,
            compact: true,
            onPressed: () async {
              await ws.saveVariables(
                  selected.environment.id, _draft ?? const []);
              setState(() => _dirty = false);
            },
          ),
      ],
      child: SizedBox(
        height: 420,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Environment list
            SizedBox(
              width: 200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('ENVIRONMENTS',
                            style: t.sectionLabelStyle
                                .copyWith(fontSize: 9.5)),
                      ),
                      StudioIconButton(
                        icon: CupertinoIcons.add,
                        size: 24,
                        tooltip: 'New environment',
                        onTap: () async {
                          final collectionId = ws.activeCollectionId;
                          if (collectionId == null) {
                            ws.showError(
                                'Select a collection first — environments live inside collections.');
                            return;
                          }
                          final name = await showStudioPrompt(
                            context,
                            title: 'New environment',
                            hint: 'e.g. staging',
                            confirmLabel: 'Create',
                          );
                          if (name != null && name.trim().isNotEmpty) {
                            // Auto-select the environment just created (by
                            // id — duplicate names can't mis-select).
                            final newId = await ws.createEnvironment(
                                collectionId, name.trim());
                            if (newId != null) {
                              setState(() {
                                _selectedEnvId = newId;
                                _draft = null;
                                _dirty = false;
                              });
                            }
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: ws.environments.isEmpty
                        ? const StudioPlaceholder(
                            icon: CupertinoIcons.layers_alt,
                            title: 'None yet',
                          )
                        : ListView(
                            children: [
                              for (final env in ws.environments)
                                _EnvListTile(
                                  env: env,
                                  selected:
                                      env.environment.id == _selectedEnvId,
                                  active: ws.activeEnvironmentId ==
                                      env.environment.id,
                                  onTap: () => _select(env),
                                  onMenu: (ctx) => showStudioMenu(ctx, [
                                    StudioMenuItem(
                                      label: ws.activeEnvironmentId ==
                                              env.environment.id
                                          ? 'Deactivate'
                                          : 'Set active',
                                      icon: CupertinoIcons.checkmark_circle,
                                      onTap: () => ws.setActiveEnvironment(
                                        ws.activeEnvironmentId ==
                                                env.environment.id
                                            ? null
                                            : env.environment.id,
                                      ),
                                    ),
                                    StudioMenuItem(
                                      label: 'Rename',
                                      icon: CupertinoIcons.pencil,
                                      onTap: () async {
                                        final name = await showStudioPrompt(
                                          context,
                                          title: 'Rename environment',
                                          initial: env.environment.name,
                                        );
                                        if (name != null &&
                                            name.trim().isNotEmpty) {
                                          await ws.renameEnvironment(
                                              env.environment.id,
                                              name.trim());
                                        }
                                      },
                                    ),
                                    const StudioMenuItem.divider(),
                                    StudioMenuItem(
                                      label: 'Delete',
                                      icon: CupertinoIcons.trash,
                                      destructive: true,
                                      onTap: () async {
                                        final ok = await showStudioConfirm(
                                          context,
                                          title: 'Delete environment',
                                          message:
                                              'Delete "${env.environment.name}" and its variables?',
                                        );
                                        if (ok) {
                                          if (_selectedEnvId ==
                                              env.environment.id) {
                                            setState(() {
                                              _selectedEnvId = null;
                                              _draft = null;
                                            });
                                          }
                                          await ws.deleteEnvironment(
                                              env.environment.id);
                                        }
                                      },
                                    ),
                                  ]),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            Container(
              width: 1,
              color: t.borderMuted,
              margin: const EdgeInsets.symmetric(horizontal: 14),
            ),
            // Variables grid
            Expanded(
              child: selected == null
                  ? const StudioPlaceholder(
                      icon: CupertinoIcons.slider_horizontal_3,
                      title: 'Select an environment',
                      subtitle:
                          'Variables are referenced as {{name}} in requests.',
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                selected.environment.name.toUpperCase(),
                                style: t.sectionLabelStyle,
                              ),
                            ),
                            if (_dirty)
                              Text(
                                'Unsaved changes',
                                style: TextStyle(
                                    color: t.warning, fontSize: 11),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Column headers, matching the row layout below
                        // (toggle + key + value(flex 2) + two icon buttons).
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              const SizedBox(width: 48), // toggle + gap
                              Expanded(
                                child: Text('KEY',
                                    style: t.sectionLabelStyle
                                        .copyWith(fontSize: 9.5)),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                flex: 2,
                                child: Text('VALUE',
                                    style: t.sectionLabelStyle
                                        .copyWith(fontSize: 9.5)),
                              ),
                              const SizedBox(width: 52), // eye + trash
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView(
                            children: [
                              for (var i = 0;
                                  i < (_draft?.length ?? 0);
                                  i++)
                                _VariableRow(
                                  key: ValueKey(_draft![i].id),
                                  variable: _draft![i],
                                  onChanged: (v) {
                                    setState(() {
                                      _draft![i] = v;
                                      _dirty = true;
                                    });
                                  },
                                  onRemove: () {
                                    setState(() {
                                      _draft!.removeAt(i);
                                      _dirty = true;
                                    });
                                  },
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: StudioButton(
                            label: 'Add variable',
                            icon: CupertinoIcons.add,
                            kind: StudioButtonKind.ghost,
                            compact: true,
                            onPressed: () {
                              setState(() {
                                _draft = [
                                  ...?_draft,
                                  EnvironmentVariable(
                                    id: newLocalId('var'),
                                    environmentid:
                                        selected.environment.id,
                                    key: '',
                                    value: '',
                                    enabled: true,
                                    isSecret: false,
                                  ),
                                ];
                                _dirty = true;
                              });
                            },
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

class _EnvListTile extends StatefulWidget {
  final EnvironmentWithVariables env;
  final bool selected;
  final bool active;
  final VoidCallback onTap;
  final void Function(BuildContext anchor) onMenu;

  const _EnvListTile({
    required this.env,
    required this.selected,
    required this.active,
    required this.onTap,
    required this.onMenu,
  });

  @override
  State<_EnvListTile> createState() => _EnvListTileState();
}

class _EnvListTileState extends State<_EnvListTile> {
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
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            color: widget.selected
                ? t.primary.withAlpha(24)
                : _hover
                    ? t.panelRaised
                    : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (widget.active)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(CupertinoIcons.checkmark_circle_fill,
                      size: 12, color: t.secondary),
                ),
              Expanded(
                child: Text(
                  widget.env.environment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (_hover)
                Builder(
                  builder: (ctx) => GestureDetector(
                    onTap: () => widget.onMenu(ctx),
                    child: Icon(CupertinoIcons.ellipsis,
                        size: 13, color: t.textMuted),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VariableRow extends StatefulWidget {
  final EnvironmentVariable variable;
  final ValueChanged<EnvironmentVariable> onChanged;
  final VoidCallback onRemove;

  const _VariableRow({
    super.key,
    required this.variable,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  State<_VariableRow> createState() => _VariableRowState();
}

class _VariableRowState extends State<_VariableRow> {
  late final TextEditingController _key =
      TextEditingController(text: widget.variable.key);
  late final TextEditingController _value =
      TextEditingController(text: widget.variable.value);

  @override
  void dispose() {
    _key.dispose();
    _value.dispose();
    super.dispose();
  }

  void _emit({bool? enabled, bool? isSecret}) {
    widget.onChanged(EnvironmentVariable(
      id: widget.variable.id,
      environmentid: widget.variable.environmentid,
      key: _key.text,
      value: _value.text,
      enabled: enabled ?? widget.variable.enabled,
      isSecret: isSecret ?? widget.variable.isSecret,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final v = widget.variable;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          StudioToggle(
            value: v.enabled,
            onChanged: (nv) => _emit(enabled: nv),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: StudioField(
              controller: _key,
              hint: 'name',
              dense: true,
              mono: true,
              onChanged: (_) => _emit(),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 2,
            child: StudioField(
              controller: _value,
              hint: 'value',
              dense: true,
              mono: true,
              obscure: v.isSecret,
              onChanged: (_) => _emit(),
            ),
          ),
          StudioIconButton(
            icon: v.isSecret
                ? CupertinoIcons.eye_slash_fill
                : CupertinoIcons.eye,
            tooltip: v.isSecret ? 'Secret' : 'Plain',
            size: 26,
            onTap: () => _emit(isSecret: !v.isSecret),
          ),
          StudioIconButton(
            icon: CupertinoIcons.trash,
            size: 26,
            color: t.error,
            onTap: widget.onRemove,
          ),
        ],
      ),
    );
  }
}
