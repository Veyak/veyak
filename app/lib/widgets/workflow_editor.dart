import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/workflow_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Workflow editor — a node graph of request steps with status-code
/// branching and variable extraction between steps.
///
/// Example: login → create pool → create volume → assign volume to user,
/// where each step extracts values (token, pool id, volume id) from its
/// response for later steps to use via `{{variable}}` interpolation.
///
/// Edges are labeled with the status code they trigger on (`200`, `401`,
/// `any`, `else`) and colored by action: muted = continue, secondary =
/// goto, green = stop (success), red = fail. Back-edges (e.g. re-login on
/// 401) dip below the nodes so loops are visible at a glance.
class WorkflowEditor extends StatefulWidget {
  const WorkflowEditor({super.key});

  @override
  State<WorkflowEditor> createState() => _WorkflowEditorState();
}

class _WorkflowEditorState extends State<WorkflowEditor> {
  String? _selectedStepId;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.watch<WorkflowStore>();
    final ws = context.watch<WorkspaceStore>();
    final workflow = store.active;

    if (workflow == null) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.arrow_right_arrow_left,
        title: 'No workflow selected',
        subtitle: 'Pick a workflow from the sidebar, or create one.',
      );
    }

    // Index the collection tree so nodes can show the request's method
    // badge and the side panel can show the request name.
    final requestsById = <String, RequestItem>{};
    final tree = ws.activeCollectionTree;
    if (tree != null) {
      void walk(List<FolderNode> nodes) {
        for (final n in nodes) {
          for (final r in n.requests) {
            requestsById[requestId(r)] = r;
          }
          walk(n.children);
        }
      }

      for (final r in tree.requests) {
        requestsById[requestId(r)] = r;
      }
      walk(tree.folders);
    }

    // Derive (never mutate during build): selection may point at a
    // deleted step.
    final selected = workflow.steps
        .followedBy(workflow.teardown)
        .where((s) => s.id == _selectedStepId)
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: name + actions
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workflow.name,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (workflow.description.isNotEmpty)
                      Text(
                        workflow.description,
                        style: TextStyle(color: t.textMuted, fontSize: 11.5),
                      ),
                  ],
                ),
              ),
              StudioButton(
                label: 'Add step',
                icon: CupertinoIcons.add,
                kind: StudioButtonKind.ghost,
                onPressed: () =>
                    _addStep(context, store, ws, workflow, requestsById),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Settings',
                icon: CupertinoIcons.gear,
                kind: StudioButtonKind.ghost,
                onPressed: () => _showSettings(context, store, workflow),
              ),
              const SizedBox(width: 8),
              if (store.running)
                StudioButton(
                  label: 'Cancel',
                  icon: CupertinoIcons.stop_fill,
                  kind: StudioButtonKind.ghost,
                  onPressed: store.cancelRun,
                )
              else
                const SizedBox.shrink(),
              const SizedBox(width: 8),
              StudioButton(
                label: store.running ? 'Running…' : 'Run workflow',
                icon: CupertinoIcons.play_fill,
                kind: StudioButtonKind.primary,
                busy: store.running,
                // Error-severity validation issues block runs — the engine
                // rejects them, so don't let the user start one.
                onPressed: store.running ||
                        store.validation.any(
                            (i) => i.severity == ValidationSeverity.error)
                    ? null
                    : () => runWorkflowWithInputs(context, store, workflow),
              ),
            ],
          ),
        ),
        Container(height: 1, color: t.borderMuted),
        // Validation strip: error-severity issues block runs.
        if (store.validation.isNotEmpty)
          _ValidationStrip(issues: store.validation),
        // Error strip: run/save failures must never be silent.
        if (store.error != null) _ErrorStrip(message: store.error!),
        // Graph + side panel
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: workflow.steps.isEmpty
                    ? StudioPlaceholder(
                        icon: CupertinoIcons.square_grid_2x2,
                        title: 'No steps yet',
                        subtitle:
                            'Add a request to start building the flow.',
                      )
                    : _WorkflowGraph(
                        workflow: workflow,
                        run: store.lastRun,
                        selectedId: selected?.id,
                        requestsById: requestsById,
                        onSelect: (id) =>
                            setState(() => _selectedStepId = id),
                      ),
              ),
              Container(width: 1, color: t.borderMuted),
              SizedBox(
                width: 340,
                child: Column(
                  children: [
                    Flexible(
                      flex: 3,
                      child: selected == null
                          ? const StudioPlaceholder(
                              icon: CupertinoIcons.cursor_rays,
                              title: 'Select a step',
                              subtitle:
                                  'Click a node in the graph to edit its extraction and status rules.',
                            )
                          : StudioScroll(
                              padding: const EdgeInsets.all(12),
                              child: _StepDetails(
                                step: selected,
                                workflow: workflow,
                                request: requestsById[selected.requestId],
                              ),
                            ),
                    ),
                    Container(height: 1, color: t.borderMuted),
                    Flexible(
                      flex: 2,
                      child: _RunResults(
                        run: store.lastRun,
                        running: store.running,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addStep(
    BuildContext context,
    WorkflowStore store,
    WorkspaceStore ws,
    Workflow workflow,
    Map<String, RequestItem> requestsById,
  ) async {
    final requests = requestsById.values.toList();
    if (requests.isEmpty) {
      await showStudioConfirm(
        context,
        title: 'No requests',
        message: 'Create a request in the active collection first.',
        confirmLabel: 'OK',
        destructive: false,
      );
      return;
    }
    final chosen = await showStudioPicker<RequestItem>(
      context,
      title: 'Pick a request',
      options: [for (final r in requests) (r, requestName(r))],
    );
    if (chosen == null) return;
    final newId = DateTime.now().microsecondsSinceEpoch.toString();
    final newStep = WorkflowStep(
      id: newId,
      name: requestName(chosen),
      requestId: requestId(chosen),
      extract: const [],
      onStatus: const [],
      conditions: const [],
      expect: const [],
      set_: const [],
      continueOnFailure: false,
    );
    // Insert after the selected step (append when nothing is selected).
    final steps = List<WorkflowStep>.from(workflow.steps);
    final selIdx = steps.indexWhere((s) => s.id == _selectedStepId);
    steps.insert(selIdx >= 0 ? selIdx + 1 : steps.length, newStep);
    await store.save(_copyWorkflow(workflow, steps: steps));
    if (mounted) setState(() => _selectedStepId = newId);
  }

  Future<void> _showSettings(
      BuildContext context, WorkflowStore store, Workflow workflow) async {
    await showStudioOverlay<void>(
      context,
      (_, close) => _WorkflowSettingsDialog(workflow: workflow, store: store, close: close),
    );
  }
}

/// Run a workflow, prompting for input overrides when it declares inputs.
/// Shared by the editor's Run button and the sidebar's Run menu item.
Future<void> runWorkflowWithInputs(
    BuildContext context, WorkflowStore store, Workflow workflow) async {
  var inputs = <String, String>{};
  if (workflow.inputs.isNotEmpty) {
    final collected = await showStudioOverlay<Map<String, String>>(
      context,
      (_, close) => _RunInputsDialog(inputs: workflow.inputs, close: close),
    );
    if (collected == null) return; // cancelled
    inputs = collected;
  }
  if (!context.mounted) return;
  await store.run(workflow.workspaceId, workflow.id, inputs: inputs);
}

/// Error strip shown below the header when a run/save/load fails.
class _ErrorStrip extends StatelessWidget {
  final String message;
  const _ErrorStrip({required this.message});

  /// Trim technical exception prefixes so users see the message, not the
  /// error type ("Exception: X" / "AppError.invalid: X" → "X").
  static String friendly(String raw) {
    var m = raw.trim();
    for (final prefix in ['Exception: ', 'AppError.', 'AppException: ']) {
      if (m.startsWith(prefix)) m = m.substring(prefix.length);
    }
    // "Invalid("...")" / "Other("...")" style wrappers.
    final paren = RegExp(r'^[A-Za-z]+\((.*)\)$', dotAll: true).firstMatch(m);
    if (paren != null) m = paren.group(1)!;
    return m;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: t.error.withValues(alpha: 0.10),
        border: Border(bottom: BorderSide(color: t.borderMuted)),
      ),
      child: Row(
        children: [
          Icon(CupertinoIcons.exclamationmark_circle_fill, size: 13, color: t.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              friendly(message),
              style: TextStyle(color: t.error, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
          StudioIconButton(
            icon: CupertinoIcons.xmark,
            tooltip: 'Dismiss',
            size: 20,
            onTap: () => context.read<WorkflowStore>().clearError(),
          ),
        ],
      ),
    );
  }
}

/// Dialog collecting run-input overrides. Fields prefill with the
/// declared defaults; leaving a field empty uses the default.
class _RunInputsDialog extends StatefulWidget {
  final List<WorkflowInput> inputs;
  final void Function([Map<String, String>? value]) close;
  const _RunInputsDialog({required this.inputs, required this.close});

  @override
  State<_RunInputsDialog> createState() => _RunInputsDialogState();
}

class _RunInputsDialogState extends State<_RunInputsDialog> {
  late final Map<String, TextEditingController> _controllers = {
    for (final i in widget.inputs) i.name: TextEditingController(text: i.default_ ?? ''),
  };

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return StudioModal(
      title: 'Run workflow',
      width: 420,
      onClose: () => widget.close(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Inputs for this run (blank uses the default):',
            style: TextStyle(color: t.textMuted, fontSize: 11.5),
          ),
          const SizedBox(height: 10),
          for (final i in widget.inputs)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        i.name,
                        style: TextStyle(
                          color: t.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (i.secret) ...[
                        const SizedBox(width: 6),
                        MethodBadge(label: 'secret', filled: false),
                      ],
                    ],
                  ),
                  if (i.description.isNotEmpty)
                    Text(
                      i.description,
                      style: TextStyle(color: t.textMuted, fontSize: 10.5),
                    ),
                  const SizedBox(height: 3),
                  StudioField(
                    controller: _controllers[i.name]!,
                    hint: i.default_ ?? '',
                    obscure: i.secret,
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              StudioButton(
                label: 'Cancel',
                kind: StudioButtonKind.ghost,
                onPressed: () => widget.close(),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Run',
                icon: CupertinoIcons.play_fill,
                kind: StudioButtonKind.primary,
                onPressed: () {
                  final overrides = <String, String>{};
                  for (final i in widget.inputs) {
                    final v = _controllers[i.name]!.text;
                    if (v.isNotEmpty && v != i.default_) overrides[i.name] = v;
                  }
                  widget.close(overrides);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Workflow settings: inputs, limits, and teardown steps.
class _WorkflowSettingsDialog extends StatelessWidget {
  final Workflow workflow;
  final WorkflowStore store;
  final void Function([void value]) close;
  const _WorkflowSettingsDialog(
      {required this.workflow, required this.store, required this.close});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final wf = workflow;

    Future<void> save(Workflow Function(Workflow) fn) async {
      await store.save(fn(wf));
      // The dialog rebuilds from the store's updated active workflow.
    }

    return StudioModal(
      title: 'Workflow settings',
      width: 560,
      height: 480,
      onClose: () => close(),
      child: StudioScroll(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('INPUTS', style: t.sectionLabelStyle),
            Text(
              'Prompted at run time; defaults may use {{builtins}}.',
              style: TextStyle(color: t.textMuted, fontSize: 10.5),
            ),
            for (final i in wf.inputs)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        // Secret inputs never show their default in cleartext.
                        '${i.name}${i.default_ != null ? ' = ${i.secret ? '••••••' : i.default_}' : ''}${i.secret ? '  (secret)' : ''}',
                        style: TextStyle(
                          color: t.textSecondary,
                          fontSize: 11,
                          fontFamily: t.monoFontFamily,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    StudioIconButton(
                      icon: CupertinoIcons.xmark,
                      size: 18,
                      onTap: () => save((w) => _copyWorkflowFull(w,
                          inputs: [for (final x in w.inputs) if (x != i) x])),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: StudioButton(
                label: 'Add input',
                icon: CupertinoIcons.add,
                kind: StudioButtonKind.ghost,
                onPressed: () async {
                  final name = await showStudioPrompt(context,
                      title: 'Input name', hint: 'pool_name', confirmLabel: 'Next');
                  if (name == null || name.trim().isEmpty) return;
                  if (!context.mounted) return;
                  final def = await showStudioPrompt(context,
                      title: 'Default (optional)', hint: 'pool-{{\$shortuuid}}', confirmLabel: 'Next');
                  if (def == null) return;
                  if (!context.mounted) return;
                  final secret = await showStudioPicker<bool>(
                    context,
                    title: 'Is this input a secret?',
                    options: const [
                      (false, 'No — visible in runs and settings'),
                      (true, 'Yes — masked everywhere (tokens, passwords)'),
                    ],
                  );
                  if (secret == null) return;
                  await save((w) => _copyWorkflowFull(w, inputs: [
                        ...w.inputs,
                        WorkflowInput(
                          name: name.trim(),
                          default_: def.isEmpty ? null : def,
                          secret: secret,
                          description: '',
                        ),
                      ]));
                },
              ),
            ),
            const SizedBox(height: 14),
            Text('LIMITS', style: t.sectionLabelStyle),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Description',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
                  ),
                  StudioButton(
                    label: wf.description.isEmpty ? 'Add' : 'Edit',
                    kind: StudioButtonKind.ghost,
                    onPressed: () async {
                      final v = await showStudioPrompt(context,
                          title: 'Workflow description',
                          hint: 'What this workflow verifies',
                          initial: wf.description);
                      if (v == null) return;
                      await save((w) => _copyWorkflowFull(w, description: v.trim()));
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Strict variables (fail on unresolved {{var}})',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
                  ),
                  StudioToggle(
                    value: wf.strictVariables,
                    onChanged: (v) =>
                        save((w) => _copyWorkflowFull(w, strictVariables: v)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Import script variables into the workflow',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
                  ),
                  StudioToggle(
                    value: wf.importScriptVars,
                    onChanged: (v) =>
                        save((w) => _copyWorkflowFull(w, importScriptVars: v)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Fail a step when its script tests fail',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
                  ),
                  StudioToggle(
                    value: wf.failOnScriptTestFailure,
                    onChanged: (v) =>
                        save((w) => _copyWorkflowFull(w, failOnScriptTestFailure: v)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Run timeout',
                        style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
                  ),
                  StudioButton(
                    label: '${wf.timeoutSecs}s',
                    kind: StudioButtonKind.ghost,
                    onPressed: () async {
                      final n = await _promptInt(
                        context,
                        title: 'Run timeout (seconds)',
                        hint: '600',
                        initial: '${wf.timeoutSecs}',
                        min: 1,
                      );
                      if (n == null) return;
                      await save((w) => _copyWorkflowFull(w, timeoutSecs: BigInt.from(n)));
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text('TEARDOWN', style: t.sectionLabelStyle),
                const SizedBox(width: 8),
                StudioIconButton(
                  icon: CupertinoIcons.add,
                  tooltip: 'Add teardown step',
                  size: 20,
                  onTap: () async {
                    final ws = context.read<WorkspaceStore>();
                    final tree = ws.activeCollectionTree;
                    if (tree == null) return;
                    final requests = <RequestItem>[];
                    void walk(List<FolderNode> nodes) {
                      for (final n in nodes) {
                        requests.addAll(n.requests);
                        walk(n.children);
                      }
                    }
                    requests.addAll(tree.requests);
                    walk(tree.folders);
                    if (requests.isEmpty) return;
                    final chosen = await showStudioPicker<RequestItem>(
                      context,
                      title: 'Pick a cleanup request',
                      options: [for (final r in requests) (r, requestName(r))],
                    );
                    if (chosen == null) return;
                    final newId =
                        DateTime.now().microsecondsSinceEpoch.toString();
                    await save((w) => _copyWorkflowFull(w, teardown: [
                          ...w.teardown,
                          WorkflowStep(
                            id: newId,
                            name: requestName(chosen),
                            requestId: requestId(chosen),
                            extract: const [],
                            onStatus: const [],
                            conditions: const [],
                            expect: const [],
                            set_: const [],
                            continueOnFailure: false,
                          ),
                        ]));
                  },
                ),
                const Spacer(),
                Text(
                  'always runs, best-effort',
                  style: TextStyle(color: t.textMuted, fontSize: 10),
                ),
              ],
            ),
            if (wf.teardown.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'No teardown steps. Add cleanup requests (delete volume/pool) here.',
                  style: TextStyle(color: t.textMuted, fontSize: 10.5),
                ),
              )
            else
              for (final s in wf.teardown)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.name + (s.runIf != null ? '  (if ${_conditionLabel(s.runIf!)})' : ''),
                          style: TextStyle(color: t.textSecondary, fontSize: 11),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      StudioIconButton(
                        icon: CupertinoIcons.xmark,
                        size: 18,
                        onTap: () => save((w) => _copyWorkflowFull(w,
                            teardown: [for (final x in w.teardown) if (x.id != s.id) x])),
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

/// Full-fidelity workflow copy for settings edits.
Workflow _copyWorkflowFull(
  Workflow w, {
  List<WorkflowInput>? inputs,
  List<WorkflowStep>? teardown,
  bool? strictVariables,
  BigInt? timeoutSecs,
  String? description,
  bool? importScriptVars,
  bool? failOnScriptTestFailure,
}) {
  return Workflow(
    id: w.id,
    workspaceId: w.workspaceId,
    name: w.name,
    description: description ?? w.description,
    steps: w.steps,
    layout: w.layout,
    strictVariables: strictVariables ?? w.strictVariables,
    timeoutSecs: timeoutSecs ?? w.timeoutSecs,
    importScriptVars: importScriptVars ?? w.importScriptVars,
    failOnScriptTestFailure: failOnScriptTestFailure ?? w.failOnScriptTestFailure,
    inputs: inputs ?? w.inputs,
    teardown: teardown ?? w.teardown,
    createdAt: w.createdAt,
    updatedAt: w.updatedAt,
  );
}

/// Validation issues strip shown between the header and the graph.
class _ValidationStrip extends StatelessWidget {
  final List<ValidationIssue> issues;
  const _ValidationStrip({required this.issues});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final errors = issues.where((i) => i.severity == ValidationSeverity.error).length;
    final warnings = issues.length - errors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: (errors > 0 ? t.error : t.warning).withValues(alpha: 0.08),
        border: Border(bottom: BorderSide(color: t.borderMuted)),
      ),
      child: Row(
        children: [
          Icon(
            errors > 0 ? CupertinoIcons.exclamationmark_octagon_fill : CupertinoIcons.exclamationmark_triangle_fill,
            size: 13,
            color: errors > 0 ? t.error : t.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [
                if (errors > 0) '$errors error${errors == 1 ? '' : 's'} block${errors == 1 ? 's' : ''} runs',
                if (warnings > 0) '$warnings warning${warnings == 1 ? '' : 's'}',
              ].join(' · '),
              style: TextStyle(
                color: errors > 0 ? t.error : t.warning,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          StudioButton(
            label: 'Details',
            kind: StudioButtonKind.ghost,
            onPressed: () => showStudioOverlay<void>(
              context,
              (_, close) => _ValidationDialog(issues: issues, close: close),
            ),
          ),
        ],
      ),
    );
  }
}

class _ValidationDialog extends StatelessWidget {
  final List<ValidationIssue> issues;
  final void Function([void value]) close;
  const _ValidationDialog({required this.issues, required this.close});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return StudioModal(
      title: 'Workflow validation',
      width: 520,
      onClose: () => close(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 400),
        child: StudioScroll(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final i in issues)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        i.severity == ValidationSeverity.error
                            ? CupertinoIcons.xmark_circle_fill
                            : CupertinoIcons.exclamationmark_triangle_fill,
                        size: 13,
                        color: i.severity == ValidationSeverity.error ? t.error : t.warning,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              i.message,
                              style: TextStyle(color: t.textPrimary, fontSize: 11.5),
                            ),
                            Text(
                              [i.code, if (i.stepId != null) 'step ${i.stepId}'].join(' · '),
                              style: TextStyle(color: t.textMuted, fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Workflow _copyWorkflow(Workflow w,
    {List<WorkflowStep>? steps, List<WorkflowNodePos>? layout}) {
  return Workflow(
    id: w.id,
    workspaceId: w.workspaceId,
    name: w.name,
    description: w.description,
    steps: steps ?? w.steps,
    layout: layout ?? w.layout,
    strictVariables: w.strictVariables,
    timeoutSecs: w.timeoutSecs,
    importScriptVars: w.importScriptVars,
    failOnScriptTestFailure: w.failOnScriptTestFailure,
    inputs: w.inputs,
    teardown: w.teardown,
    createdAt: w.createdAt,
    updatedAt: w.updatedAt,
  );
}

/// Copy a step, overriding selected fields. Every field is preserved by
/// default — never drop conditions/assertions/set when editing an
/// unrelated part of the step.
WorkflowStep _copyStep(
  WorkflowStep s, {
  String? name,
  String? requestId,
  List<StepExtraction>? extract,
  List<StatusRule>? onStatus,
  int? maxVisits,
  BigInt? timeoutMs,
  List<ConditionRule>? conditions,
  List<Assertion>? expect,
  Condition? runIf,
  List<SetVariable>? set_,
  bool? continueOnFailure,
  bool clearRunIf = false,
  bool clearMaxVisits = false,
  bool clearTimeoutMs = false,
}) {
  return WorkflowStep(
    id: s.id,
    name: name ?? s.name,
    requestId: requestId ?? s.requestId,
    extract: extract ?? s.extract,
    onStatus: onStatus ?? s.onStatus,
    maxVisits: clearMaxVisits ? null : (maxVisits ?? s.maxVisits),
    timeoutMs: clearTimeoutMs ? null : (timeoutMs ?? s.timeoutMs),
    conditions: conditions ?? s.conditions,
    expect: expect ?? s.expect,
    runIf: clearRunIf ? null : (runIf ?? s.runIf),
    set_: set_ ?? s.set_,
    continueOnFailure: continueOnFailure ?? s.continueOnFailure,
  );
}

/// Replace one step inside a list (main flow or teardown) by id.
List<WorkflowStep> _replaceStep(
    List<WorkflowStep> steps, String id, WorkflowStep Function(WorkflowStep) update) {
  return [for (final s in steps) s.id == id ? update(s) : s];
}

/// Apply an edit to a step wherever it lives (main flow or teardown) and
/// persist the workflow.
Future<void> _updateStep(WorkflowStore store, Workflow workflow, String stepId,
    WorkflowStep Function(WorkflowStep) fn) async {
  if (workflow.steps.any((s) => s.id == stepId)) {
    await store.save(_copyWorkflow(workflow,
        steps: _replaceStep(workflow.steps, stepId, fn)));
  } else {
    await store.save(_copyWorkflowFull(workflow,
        teardown: _replaceStep(workflow.teardown, stepId, fn)));
  }
}

/// Move a step one position earlier (-1) or later (+1) within its list
/// (main flow or teardown). Execution order is list order.
Future<void> _moveStep(
    WorkflowStore store, Workflow workflow, String stepId, int delta) async {
  final inMain = workflow.steps.any((s) => s.id == stepId);
  final list = List<WorkflowStep>.from(inMain ? workflow.steps : workflow.teardown);
  final i = list.indexWhere((s) => s.id == stepId);
  final j = i + delta;
  if (i < 0 || j < 0 || j >= list.length) return;
  final tmp = list[i];
  list[i] = list[j];
  list[j] = tmp;
  if (inMain) {
    await store.save(_copyWorkflow(workflow, steps: list));
  } else {
    await store.save(_copyWorkflowFull(workflow, teardown: list));
  }
}

// ---------------------------------------------------------------------------
// Graph layout
// ---------------------------------------------------------------------------

enum _EdgeKind { fallback, forward, goto, stop, fail }

class _GraphEdge {
  final String from;
  final String to;
  final String label;
  final _EdgeKind kind;
  final bool isBack;
  final int slot;

  const _GraphEdge({
    required this.from,
    required this.to,
    required this.label,
    required this.kind,
    required this.isBack,
    required this.slot,
  });
}

class _GraphLayout {
  final Map<String, Rect> nodes;
  final List<_GraphEdge> edges;
  final double width;
  final double height;
  final bool hasSuccess;
  final bool hasFailure;

  /// True when no explicit fail rule exists — the Failed terminal is
  /// rendered dimmed (failure is still possible via unhandled errors).
  final bool failureImplicit;

  /// Ids of teardown steps, rendered in a separate lane below the flow.
  final Set<String> teardownIds;

  const _GraphLayout({
    required this.nodes,
    required this.edges,
    required this.width,
    required this.height,
    required this.hasSuccess,
    required this.hasFailure,
    required this.failureImplicit,
    required this.teardownIds,
  });
}

const _nodeW = 210.0;
const _nodeH = 78.0;
const _termW = 150.0;
const _termH = 48.0;
const _startW = 110.0;
const _startH = 44.0;
const _hGap = 110.0;
const _vGap = 30.0;
const _pad = 40.0;

const _startId = '__start__';
const _successId = '__success__';
const _failureId = '__failure__';

/// Layered layout: layer 0 is the first step; forward edges (default chain
/// and forward gotos) push targets one layer right. Back-edges and
/// self-loops don't affect layering — they're drawn dipping below.
_GraphLayout _computeLayout(Workflow wf) {
  final steps = wf.steps;
  final idx = <String, int>{
    for (var i = 0; i < steps.length; i++) steps[i].id: i,
  };

  // Single pass in step order is enough: forward edges always target a
  // higher index, so a source's layer is final by the time it's processed.
  final layer = <String, int>{};
  for (var i = 0; i < steps.length; i++) {
    final id = steps[i].id;
    layer[id] ??= 0;
    void bump(String target) {
      final ti = idx[target];
      if (ti == null || ti <= i) return;
      final l = layer[id]! + 1;
      if ((layer[target] ?? -1) < l) layer[target] = l;
    }

    if (i + 1 < steps.length) bump(steps[i + 1].id);
    for (final r in steps[i].onStatus) {
      switch (r.action) {
        case StepAction_Goto(stepId: final target):
          bump(target);
        case StepAction_Continue():
          if (i + 1 < steps.length) bump(steps[i + 1].id);
        case StepAction_Stop():
        case StepAction_Fail():
        case StepAction_Retry():
          break;
      }
    }
  }

  var maxLayer = 0;
  layer.forEach((_, l) {
    if (l > maxLayer) maxLayer = l;
  });

  // Terminal nodes: success and failure are always shown — a run can fail
  // without an explicit fail rule (unhandled ≥400, assertion, timeout).
  // The failure terminal renders dimmed when no rule references it.
  var hasExplicitFail = false;
  for (final s in steps) {
    for (final r in s.onStatus) {
      if (r.action is StepAction_Fail) hasExplicitFail = true;
    }
  }
  const hasFailure = true;
  const hasSuccess = true;
  final successLayer = maxLayer + 1;
  var failLayer = maxLayer + 1;
  for (var i = 0; i < steps.length; i++) {
    for (final r in steps[i].onStatus) {
      if (r.action is StepAction_Fail && layer[steps[i].id]! + 1 > failLayer) {
        failLayer = layer[steps[i].id]! + 1;
      }
    }
  }
  if (hasFailure && failLayer == successLayer) {
    // Share the layer; the two terminals stack vertically.
  }

  final byLayer = <int, List<String>>{};
  layer.forEach((id, l) => byLayer.putIfAbsent(l, () => []).add(id));
  for (final e in byLayer.entries) {
    e.value.sort((a, b) => idx[a]!.compareTo(idx[b]!));
  }
  byLayer.putIfAbsent(successLayer, () => []).add(_successId);
  if (hasFailure) byLayer.putIfAbsent(failLayer, () => []).add(_failureId);

  final maxSlots =
      byLayer.values.map((l) => l.length).fold(0, math.max);
  final contentH = maxSlots * _nodeH + (maxSlots - 1) * _vGap;

  final rects = <String, Rect>{};
  var maxL = 0;
  byLayer.forEach((l, ids) {
    if (l > maxL) maxL = l;
    final h = ids.length * _nodeH + (ids.length - 1) * _vGap;
    var y = _pad + (contentH - h) / 2;
    for (final id in ids) {
      final isTerm = id == _successId || id == _failureId;
      final w = isTerm ? _termW : _nodeW;
      final hh = isTerm ? _termH : _nodeH;
      rects[id] = Rect.fromLTWH(
        // +1 slot: layer 0 of the canvas is the START node.
        _pad + (l + 1) * (_nodeW + _hGap),
        y + (_nodeH - hh) / 2,
        w,
        hh,
      );
      y += _nodeH + _vGap;
    }
  });

  // START node: leftmost slot, vertically aligned with the first step.
  final firstRect = rects[steps.first.id]!;
  rects[_startId] = Rect.fromLTWH(
    _pad,
    firstRect.center.dy - _startH / 2,
    _startW,
    _startH,
  );

  // Teardown lane: a horizontal row below the main flow (edges added in
  // the edge section below).
  final teardownIds = <String>{};
  if (wf.teardown.isNotEmpty) {
    final laneY = _pad + contentH + 60;
    var x = _pad + (_nodeW + _hGap); // align under the first step
    for (final ts in wf.teardown) {
      teardownIds.add(ts.id);
      rects[ts.id] = Rect.fromLTWH(x, laneY, _nodeW, _nodeH);
      x += _nodeW + _hGap;
    }
  }

  var width = _pad * 2 + (maxL + 1) * (_nodeW + _hGap) + _nodeW;
  var height = _pad * 2 + contentH;
  if (teardownIds.isNotEmpty) {
    final laneW = _pad + (_nodeW + _hGap) +
        wf.teardown.length * (_nodeW + _hGap) + _pad;
    if (laneW > width) width = laneW;
    height = _pad + contentH + 60 + _nodeH + _pad;
  }

  // Edges. Slots de-overlap parallel edges between the same node pair.
  final edges = <_GraphEdge>[];
  final slotCount = <String, int>{};
  void addEdge(String from, String to, String label, _EdgeKind kind,
      bool isBack) {
    final key = '$from->$to';
    final slot = slotCount[key] ?? 0;
    slotCount[key] = slot + 1;
    edges.add(_GraphEdge(
        from: from, to: to, label: label, kind: kind, isBack: isBack,
        slot: slot));
  }

  for (var i = 0; i < steps.length; i++) {
    final s = steps[i];
    final defaultTarget =
        i + 1 < steps.length ? steps[i + 1].id : _successId;
    if (i == 0) addEdge(_startId, s.id, '', _EdgeKind.fallback, false);
    addEdge(s.id, defaultTarget, s.onStatus.isEmpty ? '' : 'else',
        _EdgeKind.fallback, false);
    for (final r in s.onStatus) {
      final label = _statusLabel(r.status, r.statusClass);
      switch (r.action) {
        case StepAction_Continue():
          addEdge(s.id, defaultTarget, label, _EdgeKind.forward, false);
        case StepAction_Goto(stepId: final target):
          final ti = idx[target];
          if (ti == null) break;
          addEdge(s.id, target, label, _EdgeKind.goto, ti <= i);
        case StepAction_Stop():
          addEdge(s.id, _successId, label, _EdgeKind.stop, false);
        case StepAction_Fail():
          addEdge(s.id, _failureId, label, _EdgeKind.fail, false);
        case StepAction_Retry(:final maxAttempts):
          addEdge(s.id, s.id, '$label retry ×$maxAttempts', _EdgeKind.goto, true);
      }
    }
    // Condition branches: evaluated before status rules.
    for (final r in s.conditions) {
      final label = 'if ${_conditionLabel(r.when)}';
      switch (r.action) {
        case StepAction_Continue():
          addEdge(s.id, defaultTarget, label, _EdgeKind.forward, false);
        case StepAction_Goto(stepId: final target):
          final ti = idx[target];
          if (ti == null) break;
          addEdge(s.id, target, label, _EdgeKind.goto, ti <= i);
        case StepAction_Stop():
          addEdge(s.id, _successId, label, _EdgeKind.stop, false);
        case StepAction_Fail():
          addEdge(s.id, _failureId, label, _EdgeKind.fail, false);
        case StepAction_Retry(:final maxAttempts):
          addEdge(s.id, s.id, '$label retry ×$maxAttempts', _EdgeKind.goto, true);
      }
    }
  }

  // Teardown lane edges: entered from BOTH terminals — teardown runs on
  // success, failure, cancel and timeout — then chained left-to-right.
  for (var i = 0; i < wf.teardown.length; i++) {
    if (i == 0) {
      addEdge(_successId, wf.teardown[i].id, 'always', _EdgeKind.fallback, false);
      addEdge(_failureId, wf.teardown[i].id, 'always', _EdgeKind.fallback, false);
    } else {
      addEdge(wf.teardown[i - 1].id, wf.teardown[i].id, '', _EdgeKind.fallback, false);
    }
  }

  return _GraphLayout(
    nodes: rects,
    edges: edges,
    width: width,
    height: height,
    hasSuccess: hasSuccess,
    hasFailure: hasFailure,
    failureImplicit: !hasExplicitFail,
    teardownIds: teardownIds,
  );
}

/// Edge label for a status rule: the code plus a reason phrase for common
/// codes, so the graph reads "200 OK" / "401 Unauthorized" at a glance.
String _statusLabel(int status, [int? statusClass]) {
  if (statusClass != null) return '${statusClass}xx';
  const reasons = {
    200: 'OK',
    201: 'Created',
    202: 'Accepted',
    204: 'No Content',
    301: 'Redirect',
    400: 'Bad Request',
    401: 'Unauthorized',
    403: 'Forbidden',
    404: 'Not Found',
    409: 'Conflict',
    422: 'Unprocessable',
    429: 'Too Many Requests',
    500: 'Server Error',
    502: 'Bad Gateway',
    503: 'Unavailable',
    504: 'Timeout',
  };
  if (status == 0) return 'any';
  final reason = reasons[status];
  return reason == null ? '$status' : '$status $reason';
}

// ---------------------------------------------------------------------------
// Graph view
// ---------------------------------------------------------------------------

class _WorkflowGraph extends StatefulWidget {
  final Workflow workflow;
  final WorkflowRun? run;
  final String? selectedId;
  final ValueChanged<String?> onSelect;
  final Map<String, RequestItem> requestsById;

  const _WorkflowGraph({
    required this.workflow,
    required this.run,
    required this.selectedId,
    required this.onSelect,
    required this.requestsById,
  });

  @override
  State<_WorkflowGraph> createState() => _WorkflowGraphState();
}

class _WorkflowGraphState extends State<_WorkflowGraph> {
  final _viewController = TransformationController();

  /// User-dragged node positions (step id → canvas top-left), in layout
  /// coordinates. Seeded from `workflow.layout`; steps without an entry use
  /// the automatic layered layout.
  Map<String, Offset> _positions = {};
  String? _draggingId;

  @override
  void initState() {
    super.initState();
    _positions = _fromModel(widget.workflow.layout);
    // Fit the graph into the viewport on first show.
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitToView());
  }

  /// Scale and center the graph so the whole flow is visible on open.
  void _fitToView() {
    if (!mounted) return;
    final layout = _computeLayout(widget.workflow);
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final viewport = box.size;
    if (layout.width <= 0 || layout.height <= 0) return;
    final scale = (viewport.width / (layout.width + 80))
        .clamp(0.3, 1.0)
        .clamp(0.3, 2.5);
    final tx = (viewport.width - layout.width * scale) / 2;
    final ty = (viewport.height - layout.height * scale) / 2;
    setState(() {
      _viewController.value = Matrix4.identity()
        ..translate(tx, ty)
        ..scale(scale);
    });
  }

  @override
  void didUpdateWidget(_WorkflowGraph old) {
    super.didUpdateWidget(old);
    if (old.workflow.id != widget.workflow.id ||
        old.workflow.layout.length != widget.workflow.layout.length) {
      _positions = _fromModel(widget.workflow.layout);
    }
  }

  @override
  void dispose() {
    _viewController.dispose();
    super.dispose();
  }

  static Map<String, Offset> _fromModel(List<WorkflowNodePos> layout) => {
        for (final p in layout) p.stepId: Offset(p.x, p.y),
      };

  Future<void> _persistPositions() async {
    setState(() => _draggingId = null);
    final store = context.read<WorkflowStore>();
    final wf = widget.workflow;
    final stepIds =
        wf.steps.followedBy(wf.teardown).map((s) => s.id).toSet();
    final layout = [
      for (final e in _positions.entries)
        if (stepIds.contains(e.key))
          WorkflowNodePos(stepId: e.key, x: e.value.dx, y: e.value.dy),
    ];
    await store.save(_copyWorkflow(wf, layout: layout));
  }

  void _zoom(double factor) {
    setState(() {
      final current = _viewController.value.getMaxScaleOnAxis();
      final next = (current * factor).clamp(0.3, 2.5);
      _viewController.value = Matrix4.identity()..scale(next);
    });
  }

  Future<void> _resetLayout() async {
    setState(() => _positions = {});
    await context
        .read<WorkflowStore>()
        .save(_copyWorkflow(widget.workflow, layout: const []));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final workflow = widget.workflow;
    final layout = _computeLayout(workflow);

    // Manual positions override the automatic layout.
    final nodes = <String, Rect>{
      for (final e in layout.nodes.entries)
        e.key: _positions[e.key] != null
            ? Rect.fromLTWH(_positions[e.key]!.dx, _positions[e.key]!.dy,
                e.value.width, e.value.height)
            : e.value,
    };

    return ClipRect(
      child: LayoutBuilder(
        builder: (context, viewport) {
          // Center small graphs in the viewport; large graphs pan.
          final canvasW = math.max(layout.width, viewport.maxWidth);
          final canvasH = math.max(layout.height, viewport.maxHeight);
          final origin = Offset(
            (canvasW - layout.width) / 2,
            (canvasH - layout.height) / 2,
          );
          return Stack(
            children: [
              InteractiveViewer(
                transformationController: _viewController,
                constrained: false,
                boundaryMargin: const EdgeInsets.all(240),
                minScale: 0.3,
                maxScale: 2.5,
                child: GestureDetector(
                  onTap: () => widget.onSelect(null),
                  child: SizedBox(
                    width: canvasW,
                    height: canvasH,
                    child: Stack(
                      children: [
                        // Grid covers the whole pannable canvas.
                        Positioned.fill(
                          child: CustomPaint(painter: _GridPainter(t: t)),
                        ),
                        Positioned(
                          left: origin.dx,
                          top: origin.dy,
                          child: CustomPaint(
                            size: Size(layout.width, layout.height),
                            painter:
                                _EdgePainter(layout: layout, nodes: nodes, t: t),
                          ),
                        ),
                        Positioned.fromRect(
                          rect: nodes[_startId]!.shift(origin),
                          child: const _StartNode(),
                        ),
                        for (var i = 0; i < workflow.steps.length; i++)
                          Positioned.fromRect(
                            rect: nodes[workflow.steps[i].id]!.shift(origin),
                            child: GestureDetector(
                              onTap: () =>
                                  widget.onSelect(workflow.steps[i].id),
                              onPanStart: (_) => setState(
                                  () => _draggingId = workflow.steps[i].id),
                              onPanUpdate: (d) {
                                final id = workflow.steps[i].id;
                                final scale =
                                    _viewController.value.getMaxScaleOnAxis();
                                setState(() {
                                  final base = _positions[id] ??
                                      layout.nodes[id]!.topLeft;
                                  _positions[id] = base + d.delta / scale;
                                });
                              },
                              onPanEnd: (_) => _persistPositions(),
                              onPanCancel: () =>
                                  setState(() => _draggingId = null),
                              child: FocusableActionDetector(
                                autofocus: i == 0,
                                shortcuts: {
                                  const SingleActivator(LogicalKeyboardKey.enter):
                                      const ActivateIntent(),
                                  const SingleActivator(LogicalKeyboardKey.space):
                                      const ActivateIntent(),
                                },
                                actions: {
                                  ActivateIntent: CallbackAction<Intent>(
                                    onInvoke: (_) {
                                      widget.onSelect(workflow.steps[i].id);
                                      return null;
                                    },
                                  ),
                                },
                                child: Semantics(
                                  label:
                                      'Workflow step ${workflow.steps[i].name}',
                                  button: true,
                                  child: _StepNode(
                                  step: workflow.steps[i],
                                  index: i,
                                  run: widget.run,
                                  selected: workflow.steps[i].id ==
                                      widget.selectedId,
                                  dragging:
                                      _draggingId == workflow.steps[i].id,
                                  request: widget.requestsById[
                                      workflow.steps[i].requestId],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        for (var i = 0; i < workflow.teardown.length; i++)
                          Positioned.fromRect(
                            rect: nodes[workflow.teardown[i].id]!.shift(origin),
                            child: GestureDetector(
                              onTap: () =>
                                  widget.onSelect(workflow.teardown[i].id),
                              onPanStart: (_) => setState(() =>
                                  _draggingId = workflow.teardown[i].id),
                              onPanUpdate: (d) {
                                final id = workflow.teardown[i].id;
                                final scale =
                                    _viewController.value.getMaxScaleOnAxis();
                                setState(() {
                                  final base = _positions[id] ??
                                      layout.nodes[id]!.topLeft;
                                  _positions[id] = base + d.delta / scale;
                                });
                              },
                              onPanEnd: (_) => _persistPositions(),
                              onPanCancel: () =>
                                  setState(() => _draggingId = null),
                              child: Semantics(
                                label:
                                    'Teardown step ${workflow.teardown[i].name}',
                                button: true,
                                child: _StepNode(
                                  step: workflow.teardown[i],
                                  index: i,
                                  run: widget.run,
                                  selected: workflow.teardown[i].id ==
                                      widget.selectedId,
                                  dragging:
                                      _draggingId == workflow.teardown[i].id,
                                  isTeardown: true,
                                  request: widget.requestsById[
                                      workflow.teardown[i].requestId],
                                ),
                              ),
                            ),
                          ),
                        Positioned.fromRect(
                          rect: nodes[_successId]!.shift(origin),
                          child: const _TerminalNode(
                            icon: CupertinoIcons.checkmark_circle_fill,
                            label: 'Success',
                            isError: false,
                          ),
                        ),
                        Positioned.fromRect(
                          rect: nodes[_failureId]!.shift(origin),
                          child: Opacity(
                            opacity: layout.failureImplicit ? 0.45 : 1,
                            child: const _TerminalNode(
                              icon: CupertinoIcons.xmark_circle_fill,
                              label: 'Failed',
                              isError: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned(
                left: 12,
                bottom: 12,
                child: _GraphLegend(),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  decoration: BoxDecoration(
                    color: t.panel,
                    borderRadius: BorderRadius.circular(t.radiusMd),
                    border: Border.all(color: t.borderMuted),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StudioIconButton(
                        icon: CupertinoIcons.minus,
                        tooltip: 'Zoom out',
                        size: 26,
                        onTap: () => _zoom(0.8),
                      ),
                      StudioIconButton(
                        icon: CupertinoIcons.plus,
                        tooltip: 'Zoom in',
                        size: 26,
                        onTap: () => _zoom(1.25),
                      ),
                      StudioIconButton(
                        icon: CupertinoIcons.fullscreen,
                        tooltip: 'Reset zoom',
                        size: 26,
                        onTap: () => setState(() =>
                            _viewController.value = Matrix4.identity()),
                      ),
                    ],
                  ),
                ),
              ),
              if (_positions.isNotEmpty)
                Positioned(
                  right: 12,
                  top: 12,
                  child: StudioButton(
                    label: 'Reset layout',
                    icon: CupertinoIcons.arrow_counterclockwise,
                    kind: StudioButtonKind.ghost,
                    compact: true,
                    onPressed: _resetLayout,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StepNode extends StatelessWidget {
  final WorkflowStep step;
  final int index;
  final WorkflowRun? run;
  final bool selected;
  final bool dragging;
  final RequestItem? request;
  final bool isTeardown;

  const _StepNode({
    required this.step,
    required this.index,
    required this.run,
    required this.selected,
    required this.dragging,
    required this.request,
    this.isTeardown = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final stepRun = run?.steps.where((s) => s.stepId == step.id).firstOrNull;
    final statusCode = stepRun?.status;

    var border = selected
        ? t.primary
        : isTeardown
            ? t.warning.withValues(alpha: 0.6)
            : t.borderMuted;
    if (stepRun != null) {
      border = stepRun.error != null
          ? t.error
          : (statusCode != null && statusCode < 400)
              ? t.success
              : t.warning;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: border, width: selected ? 1.6 : 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0x55000000),
            blurRadius: dragging ? 18 : 10,
          ),
        ],
      ),
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                if (step.runIf != null) ...[
                  MethodBadge(label: 'if', filled: false),
                  const SizedBox(width: 4),
                ],
                if (request != null)
                  MethodBadge(label: requestBadgeLabel(request!))
                else
                  Container(
                    width: 18,
                    height: 18,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.primary.withAlpha(28),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: t.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    step.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (statusCode != null) _StatusBadge(status: statusCode),
              ],
            ),
            if (request != null) ...[
              const SizedBox(height: 2),
              Text(
                requestUrl(request!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: t.textMuted,
                  fontSize: 9.5,
                  fontFamily: t.monoFontFamily,
                ),
              ),
            ],
            const SizedBox(height: 3),
            Text(
              '${isTeardown ? 'teardown · ' : ''}${step.extract.length} extract · ${step.onStatus.length} rules · ${step.conditions.length} cond · ${step.expect.length} assert',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: t.textMuted, fontSize: 10),
            ),
          ],
        ),
    );
  }
}

/// Entry-point pill at the left of the graph.
class _StartNode extends StatelessWidget {
  const _StartNode();

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return Container(
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: t.primary.withAlpha(160), width: 1.4),
        boxShadow: [
          BoxShadow(color: t.primary.withAlpha(40), blurRadius: 14),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(CupertinoIcons.play_fill, size: 12, color: t.primary),
          const SizedBox(width: 6),
          Text(
            'START',
            style: TextStyle(
              color: t.primary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fixed legend overlay at the bottom-left of the graph canvas.
class _GraphLegend extends StatelessWidget {
  const _GraphLegend();

  @override
  Widget build(BuildContext context) {
    final t = context.studio;

    Widget item(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration:
                  BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: t.textMuted, fontSize: 10)),
          ],
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: t.panel.withAlpha(230),
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(t.textMuted, 'continue / else'),
          const SizedBox(width: 12),
          item(t.secondary, 'goto'),
          const SizedBox(width: 12),
          item(t.success, 'stop · success'),
          const SizedBox(width: 12),
          item(t.error, 'fail'),
        ],
      ),
    );
  }
}

class _TerminalNode extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isError;

  const _TerminalNode({
    required this.icon,
    required this.label,
    required this.isError,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final color = isError ? t.error : t.success;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: color, width: 1.4),
        boxShadow: [
          BoxShadow(color: color.withAlpha(50), blurRadius: 16),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: color),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  isError ? 'WORKFLOW FAILED' : 'WORKFLOW COMPLETE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(color: t.textMuted, fontSize: 9.5),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Edge painter
// ---------------------------------------------------------------------------

/// Blueprint-style background: solid fill + grid lines over the whole
/// pannable canvas.
class _GridPainter extends CustomPainter {
  final StudioTheme t;
  _GridPainter({required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = t.bg);
    const step = 28.0;
    final paint = Paint()
      ..color = t.borderMuted.withAlpha(130)
      ..strokeWidth = 0.6;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => oldDelegate.t != t;
}

class _EdgePainter extends CustomPainter {
  final _GraphLayout layout;

  /// Resolved node rects (manual drag positions override the auto layout).
  final Map<String, Rect> nodes;
  final StudioTheme t;

  _EdgePainter({required this.layout, required this.nodes, required this.t});

  @override
  void paint(Canvas canvas, Size size) {
    for (final e in layout.edges) {
      final sr = nodes[e.from]!;
      final tr = nodes[e.to]!;
      final color = switch (e.kind) {
        _EdgeKind.fallback => t.textMuted,
        _EdgeKind.forward => t.textMuted,
        _EdgeKind.goto => t.secondary,
        _EdgeKind.stop => t.success,
        _EdgeKind.fail => t.error,
      };

      late final Offset p0, p1, c1, c2;
      if (e.from == e.to) {
        // Self-loop: arc out of the node's right side and back in.
        p0 = Offset(sr.right, sr.top + sr.height * 0.32);
        p1 = Offset(sr.right, sr.top + sr.height * 0.68);
        c1 = Offset(sr.right + 46, sr.top - 8);
        c2 = Offset(sr.right + 46, sr.bottom + 8);
      } else if (e.isBack) {
        // Back-edge: dip below the nodes so loops read clearly. The dip
        // grows with the spanned distance so nested loops don't collide.
        final dip = 34.0 + (sr.center.dx - tr.center.dx).abs() * 0.14;
        p0 = Offset(sr.center.dx, sr.bottom);
        p1 = Offset(tr.center.dx, tr.bottom);
        c1 = Offset(p0.dx, p0.dy + dip);
        c2 = Offset(p1.dx, p1.dy + dip);
      } else {
        final off = e.slot * 16.0;
        p0 = Offset(sr.right, sr.center.dy + off * 0.4);
        p1 = Offset(tr.left, tr.center.dy + off * 0.4);
        final dx = math.max(36.0, (p1.dx - p0.dx) / 2);
        c1 = Offset(p0.dx + dx, p0.dy + off);
        c2 = Offset(p1.dx - dx, p1.dy + off);
      }

      final path = Path()
        ..moveTo(p0.dx, p0.dy)
        ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p1.dx, p1.dy);
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );

      // Arrowhead at the target, aligned with the end tangent.
      final angle = math.atan2(p1.dy - c2.dy, p1.dx - c2.dx);
      _drawArrow(canvas, p1, angle, color);

      // Status-code chip at the curve midpoint.
      if (e.label.isNotEmpty) {
        final mid = _cubic(p0, c1, c2, p1, 0.5);
        _drawLabel(canvas, mid, e.label, color);
      }
    }
  }

  void _drawArrow(Canvas canvas, Offset tip, double angle, Color color) {
    const s = 7.0;
    final a1 = angle - 0.42;
    final a2 = angle + 0.42;
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(tip.dx - s * math.cos(a1), tip.dy - s * math.sin(a1))
      ..lineTo(tip.dx - s * math.cos(a2), tip.dy - s * math.sin(a2))
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  /// Filled status pill on the edge — dark bold text on the edge color,
  /// readable at a glance ("200 OK", "401 Unauthorized", "else").
  void _drawLabel(Canvas canvas, Offset at, String label, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: t.bg,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          fontFamily: t.monoFontFamily,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(
          center: at, width: tp.width + 14, height: tp.height + 8),
      const Radius.circular(99),
    );
    canvas.drawRRect(rect, Paint()..color = color);
    tp.paint(canvas, Offset(at.dx - tp.width / 2, at.dy - tp.height / 2));
  }

  static Offset _cubic(Offset p0, Offset c1, Offset c2, Offset p1, double t) {
    final u = 1 - t;
    return Offset(
      u * u * u * p0.dx +
          3 * u * u * t * c1.dx +
          3 * u * t * t * c2.dx +
          t * t * t * p1.dx,
      u * u * u * p0.dy +
          3 * u * u * t * c1.dy +
          3 * u * t * t * c2.dy +
          t * t * t * p1.dy,
    );
  }

  @override
  bool shouldRepaint(_EdgePainter oldDelegate) => true;
}

// ---------------------------------------------------------------------------
// Side panel: selected step details
// ---------------------------------------------------------------------------

class _StepDetails extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  final RequestItem? request;

  const _StepDetails({
    required this.step,
    required this.workflow,
    required this.request,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(WorkflowStep Function(WorkflowStep) fn) =>
        _updateStep(store, workflow, step.id, fn);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                step.name,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            StudioIconButton(
              icon: CupertinoIcons.pencil,
              tooltip: 'Rename step',
              size: 22,
              onTap: () async {
                final name = await showStudioPrompt(
                  context,
                  title: 'Rename step',
                  initial: step.name,
                );
                if (name == null || name.trim().isEmpty) return;
                await update((s) => _copyStep(s, name: name.trim()));
              },
            ),
            // Reorder within the list the step lives in (main flow or
            // teardown) — execution order is list order. Disabled at the
            // list boundaries.
            Builder(builder: (context) {
              final list = workflow.steps.any((s) => s.id == step.id)
                  ? workflow.steps
                  : workflow.teardown;
              final idx = list.indexWhere((s) => s.id == step.id);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StudioIconButton(
                    icon: CupertinoIcons.arrow_up,
                    tooltip: 'Move earlier',
                    size: 22,
                    color: idx <= 0 ? t.borderMuted : null,
                    onTap: idx <= 0
                        ? null
                        : () => _moveStep(store, workflow, step.id, -1),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.arrow_down,
                    tooltip: 'Move later',
                    size: 22,
                    color: idx >= list.length - 1 ? t.borderMuted : null,
                    onTap: idx >= list.length - 1
                        ? null
                        : () => _moveStep(store, workflow, step.id, 1),
                  ),
                ],
              );
            }),
            StudioIconButton(
              icon: CupertinoIcons.doc_on_doc,
              tooltip: 'Duplicate step',
              size: 22,
              onTap: () async {
                final copy = _copyStep(step);
                final newId =
                    '${step.id}-copy-${DateTime.now().microsecondsSinceEpoch}';
                final duplicated = WorkflowStep(
                  id: newId,
                  name: '${copy.name} copy',
                  requestId: copy.requestId,
                  extract: copy.extract,
                  onStatus: copy.onStatus,
                  maxVisits: copy.maxVisits,
                  timeoutMs: copy.timeoutMs,
                  conditions: copy.conditions,
                  expect: copy.expect,
                  runIf: copy.runIf,
                  set_: copy.set_,
                  continueOnFailure: copy.continueOnFailure,
                );
                final inMain = workflow.steps.any((s) => s.id == step.id);
                final list = List<WorkflowStep>.from(
                    inMain ? workflow.steps : workflow.teardown);
                final idx = list.indexWhere((s) => s.id == step.id);
                list.insert(idx + 1, duplicated);
                if (inMain) {
                  await store.save(_copyWorkflow(workflow, steps: list));
                } else {
                  await store.save(
                      _copyWorkflowFull(workflow, teardown: list));
                }
              },
            ),
            StudioIconButton(
              icon: CupertinoIcons.trash,
              tooltip: 'Remove step',
              size: 22,
              color: t.error,
              onTap: () async {
                if (workflow.steps.any((s) => s.id == step.id)) {
                  final steps = List<WorkflowStep>.from(workflow.steps)
                    ..removeWhere((s) => s.id == step.id);
                  await store.save(_copyWorkflow(workflow, steps: steps));
                } else {
                  final teardown = List<WorkflowStep>.from(workflow.teardown)
                    ..removeWhere((s) => s.id == step.id);
                  await store.save(_copyWorkflowFull(workflow, teardown: teardown));
                }
              },
            ),
          ],
        ),
        Text(
          request != null
              ? 'Request: ${requestName(request!)}'
              : 'Request: ${step.requestId} (missing)',
          style: TextStyle(color: t.textMuted, fontSize: 11),
        ),
        const SizedBox(height: 10),
        _StepOptions(step: step, workflow: workflow),
        const SizedBox(height: 8),
        _ExtractionEditor(step: step, workflow: workflow),
        const SizedBox(height: 8),
        _ConditionEditor(step: step, workflow: workflow),
        const SizedBox(height: 8),
        _StatusRuleEditor(step: step, workflow: workflow),
        const SizedBox(height: 8),
        _AssertionEditor(step: step, workflow: workflow),
        const SizedBox(height: 8),
        _SetEditor(step: step, workflow: workflow),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Step options: run_if, loop guard, timeout, continue-on-failure
// ---------------------------------------------------------------------------

class _StepOptions extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _StepOptions({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(WorkflowStep Function(WorkflowStep) fn) =>
        _updateStep(store, workflow, step.id, fn);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('OPTIONS', style: t.sectionLabelStyle),
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Text(
            'Dragging a node moves only its layout — use ↑ ↓ to reorder execution.',
            style: TextStyle(color: t.textMuted, fontSize: 10),
          ),
        ),
        const SizedBox(height: 4),
        _optionRow(
          t,
          label: 'Run only if',
          value: step.runIf == null ? 'always' : _conditionLabel(step.runIf!),
          onTap: () async {
            final result = await showStudioOverlay<(Condition, StepAction?)>(
              context,
              (_, close) => _ConditionEditDialog(
                workflow: workflow,
                title: 'Run only if',
                initialCondition: step.runIf,
                includeAction: false,
                close: close,
              ),
            );
            if (result == null) return;
            await update((s) => _copyStep(s, runIf: result.$1));
          },
        ),
        _optionRow(
          t,
          label: 'Loop guard',
          value: 'max ${step.maxVisits ?? 10} visits',
          onTap: () async {
            final n = await _promptInt(
              context,
              title: 'Max visits per run',
              hint: '10',
              initial: '${step.maxVisits ?? 10}',
              min: 1,
            );
            if (n == null) return;
            await update((s) => _copyStep(s, maxVisits: n));
          },
        ),
        _optionRow(
          t,
          label: 'Step timeout',
          value: step.timeoutMs == null ? 'default' : '${step.timeoutMs}ms',
          onTap: () async {
            final v = await showStudioPrompt(
              context,
              title: 'Step timeout (ms, empty = default)',
              hint: '30000',
              initial: step.timeoutMs?.toString() ?? '',
            );
            if (v == null) return; // cancelled
            if (v.trim().isEmpty) {
              await update((s) => _copyStep(s, clearTimeoutMs: true));
              return;
            }
            final n = int.tryParse(v.trim());
            if (n == null || n < 1) {
              if (!context.mounted) return;
              final retry = await _promptInt(
                context,
                title: 'Step timeout (ms)',
                hint: 'Invalid — enter milliseconds, e.g. 30000',
                initial: v,
                min: 1,
              );
              if (retry == null) return;
              await update((s) => _copyStep(s, timeoutMs: BigInt.from(retry)));
              return;
            }
            await update((s) => _copyStep(s, timeoutMs: BigInt.from(n)));
          },
        ),
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Continue on assertion failure',
                  style: TextStyle(color: t.textSecondary, fontSize: 11),
                ),
              ),
              StudioToggle(
                value: step.continueOnFailure,
                onChanged: (v) => update((s) => _copyStep(s, continueOnFailure: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _optionRow(StudioTheme t,
      {required String label, required String value, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: TextStyle(color: t.textMuted, fontSize: 11)),
          ),
          Expanded(
            child: GestureDetector(
              onTap: onTap,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Text(
                  value,
                  style: TextStyle(
                    color: t.textSecondary,
                    fontSize: 11,
                    fontFamily: t.monoFontFamily,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Extraction + status rule editors
// ---------------------------------------------------------------------------

/// One-dialog set-variable editor: name + value. Used for add and edit.
class _SetVarEditDialog extends StatefulWidget {
  final SetVariable? initial;
  final void Function([SetVariable? value]) close;

  const _SetVarEditDialog({required this.close, this.initial});

  @override
  State<_SetVarEditDialog> createState() => _SetVarEditDialogState();
}

class _SetVarEditDialogState extends State<_SetVarEditDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?.name ?? '');
  late final TextEditingController _value =
      TextEditingController(text: widget.initial?.value ?? '');

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  bool get _valid => _name.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return StudioModal(
      title: widget.initial == null ? 'Set variable' : 'Edit variable',
      width: 420,
      onClose: () => widget.close(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Variable name', style: t.sectionLabelStyle),
          const SizedBox(height: 4),
          StudioField(
            controller: _name,
            hint: 'pool_created',
            mono: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Text('Value (may interpolate)', style: t.sectionLabelStyle),
          const SizedBox(height: 4),
          StudioField(
            controller: _value,
            hint: 'true  ·  {{pool_id}}',
            mono: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              StudioButton(
                label: 'Cancel',
                kind: StudioButtonKind.ghost,
                onPressed: () => widget.close(),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Save',
                kind: StudioButtonKind.primary,
                onPressed: !_valid
                    ? null
                    : () => widget.close(SetVariable(
                        name: _name.text.trim(), value: _value.text)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One-dialog extraction editor: source path, target variable, and the
/// required/secret toggles. Used for both add and edit.
class _ExtractionEditDialog extends StatefulWidget {
  final StepExtraction? initial;
  final void Function([StepExtraction? value]) close;

  const _ExtractionEditDialog({required this.close, this.initial});

  @override
  State<_ExtractionEditDialog> createState() => _ExtractionEditDialogState();
}

class _ExtractionEditDialogState extends State<_ExtractionEditDialog> {
  late final TextEditingController _from =
      TextEditingController(text: widget.initial?.from ?? '');
  late final TextEditingController _to =
      TextEditingController(text: widget.initial?.to ?? '');
  late bool _required = widget.initial?.required_ ?? true;
  late bool _secret = widget.initial?.secret ?? false;

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  bool get _valid => _from.text.trim().isNotEmpty && _to.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return StudioModal(
      title: widget.initial == null ? 'Add extraction' : 'Edit extraction',
      width: 420,
      onClose: () => widget.close(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Extract from response', style: t.sectionLabelStyle),
          const SizedBox(height: 4),
          StudioField(
            controller: _from,
            hint: 'body.token  ·  body.\$.data.id  ·  header.Authorization',
            mono: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Text('Into variable', style: t.sectionLabelStyle),
          const SizedBox(height: 4),
          StudioField(
            controller: _to,
            hint: 'token',
            mono: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text('Required (missing value fails the step)',
                    style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
              ),
              StudioToggle(
                value: _required,
                onChanged: (v) => setState(() => _required = v),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Text('Secret (masked in runs and API output)',
                    style: TextStyle(color: t.textSecondary, fontSize: 11.5)),
              ),
              StudioToggle(
                value: _secret,
                onChanged: (v) => setState(() => _secret = v),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              StudioButton(
                label: 'Cancel',
                kind: StudioButtonKind.ghost,
                onPressed: () => widget.close(),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Save',
                kind: StudioButtonKind.primary,
                onPressed: !_valid
                    ? null
                    : () => widget.close(StepExtraction(
                          from: _from.text.trim(),
                          to: _to.text.trim(),
                          secret: _secret,
                          required_: _required,
                          default_: widget.initial?.default_,
                        )),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExtractionEditor extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _ExtractionEditor({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(List<StepExtraction> extract) =>
        _updateStep(store, workflow, step.id, (s) => _copyStep(s, extract: extract));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('EXTRACT', style: t.sectionLabelStyle),
            const Spacer(),
            StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'Add extraction',
              size: 22,
              onTap: () async {
                final created = await showStudioOverlay<StepExtraction>(
                  context,
                  (_, close) => _ExtractionEditDialog(close: close),
                );
                if (created == null) return;
                await update([...step.extract, created]);
              },
            ),
          ],
        ),
        if (step.extract.isEmpty)
          Text(
            'No variables extracted. Add one to pass values to later steps.',
            style: TextStyle(color: t.textMuted, fontSize: 10.5),
          )
        else
          for (final e in step.extract)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        // Edit: reopen the single-dialog editor prefilled.
                        final edited = await showStudioOverlay<StepExtraction>(
                          context,
                          (_, close) =>
                              _ExtractionEditDialog(close: close, initial: e),
                        );
                        if (edited == null) return;
                        await update([
                          for (final x in step.extract) x == e ? edited : x,
                        ]);
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(
                          '${e.from}  →  {{${e.to}}}',
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontFamily: t.monoFontFamily,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  _miniToggle(
                    t,
                    label: 'required',
                    tooltip: e.required_
                        ? 'Required: missing value fails the step'
                        : 'Optional: missing value is ignored',
                    value: e.required_,
                    onChanged: (v) => update([
                      for (final x in step.extract)
                        x == e
                            ? StepExtraction(
                                from: x.from,
                                to: x.to,
                                secret: x.secret,
                                required_: v,
                                default_: x.default_,
                              )
                            : x,
                    ]),
                  ),
                  _miniToggle(
                    t,
                    label: 'secret',
                    tooltip: e.secret ? 'Secret: masked in runs' : 'Not secret',
                    value: e.secret,
                    onChanged: (v) => update([
                      for (final x in step.extract)
                        x == e
                            ? StepExtraction(
                                from: x.from,
                                to: x.to,
                                secret: v,
                                required_: x.required_,
                                default_: x.default_,
                              )
                            : x,
                    ]),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.xmark,
                    size: 18,
                    onTap: () async {
                      await update([
                        for (final x in step.extract)
                          if (x != e) x,
                      ]);
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

Widget _miniToggle(StudioTheme t,
    {required String label,
    required String tooltip,
    required bool value,
    required ValueChanged<bool> onChanged}) {
  return StudioTooltip(
    message: tooltip,
    child: GestureDetector(
      onTap: () => onChanged(!value),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          margin: const EdgeInsets.only(left: 4),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: value ? t.secondary.withValues(alpha: 0.15) : t.panelRaised,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: value ? t.secondary : t.borderMuted),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: value ? t.secondary : t.textMuted,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ),
  );
}

class _StatusRuleEditor extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _StatusRuleEditor({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(List<StatusRule> rules) =>
        _updateStep(store, workflow, step.id, (s) => _copyStep(s, onStatus: rules));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('ON STATUS', style: t.sectionLabelStyle),
            const Spacer(),
            StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'Add status rule',
              size: 22,
              onTap: () async {
                // Re-prompt until the matcher is valid or cancelled.
                (int, int?)? parsed;
                var hint = '200  ·  401  ·  2xx  ·  0 = any';
                var initial = '';
                while (parsed == null) {
                  final status = await showStudioPrompt(
                    context,
                    title: 'When status is',
                    hint: hint,
                    initial: initial,
                    confirmLabel: 'Next',
                  );
                  if (status == null) return; // cancelled
                  parsed = _parseStatusMatcher(status.trim());
                  if (parsed == null) {
                    hint = 'Invalid — use a code (200), class (2xx) or "any"';
                    initial = status;
                    if (!context.mounted) return;
                  }
                }
                if (!context.mounted) return;
                final action = await _pickAction(context, workflow);
                if (action == null) return;
                await update([
                  ...step.onStatus,
                  StatusRule(
                    status: parsed.$1,
                    statusClass: parsed.$2,
                    action: action,
                  ),
                ]);
              },
            ),
          ],
        ),
        if (step.onStatus.isEmpty)
          Text(
            'Default: continue to the next step.',
            style: TextStyle(color: t.textMuted, fontSize: 10.5),
          )
        else
          for (final r in step.onStatus)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        // Edit: reopen matcher + action prefilled.
                        (int, int?)? parsed;
                        var hint = '200  ·  401  ·  2xx  ·  0 = any';
                        var initial = _matcherLabel(r);
                        while (parsed == null) {
                          final status = await showStudioPrompt(
                            context,
                            title: 'When status is',
                            hint: hint,
                            initial: initial,
                            confirmLabel: 'Next',
                          );
                          if (status == null) return; // cancelled
                          parsed = _parseStatusMatcher(status.trim());
                          if (parsed == null) {
                            hint = 'Invalid — use a code (200), class (2xx) or "any"';
                            initial = status;
                            if (!context.mounted) return;
                          }
                        }
                        if (!context.mounted) return;
                        final action = await _pickAction(context, workflow);
                        if (action == null) return;
                        await update([
                          for (final x in step.onStatus)
                            x == r
                                ? StatusRule(
                                    status: parsed.$1,
                                    statusClass: parsed.$2,
                                    action: action,
                                  )
                                : x,
                        ]);
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(
                          '${_matcherLabel(r)}  →  ${_actionLabel(workflow, r.action)}',
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontFamily: t.monoFontFamily,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.xmark,
                    size: 18,
                    onTap: () async {
                      await update([
                        for (final x in step.onStatus)
                          if (x != r) x,
                      ]);
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// Parse a status matcher: "200" → exact, "2xx"/"2XX" → class, "0"/"any"
/// → catch-all.
(int, int?)? _parseStatusMatcher(String input) {
  if (input.isEmpty) return null;
  final lower = input.toLowerCase();
  if (lower == 'any') return (0, null);
  if (lower.length == 3 && lower.endsWith('xx')) {
    final c = int.tryParse(lower[0]);
    if (c != null && c >= 1 && c <= 5) return (0, c);
    return null;
  }
  final code = int.tryParse(lower);
  if (code == null || code < 0 || code > 599) return null;
  return (code, null);
}

/// Prompt for an integer, re-prompting with an error hint on invalid
/// input instead of silently discarding. Returns null only on cancel.
Future<int?> _promptInt(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
  int? min,
  int? max,
}) async {
  var currentHint = hint;
  var currentInitial = initial;
  while (true) {
    final v = await showStudioPrompt(
      context,
      title: title,
      hint: currentHint,
      initial: currentInitial,
    );
    if (v == null) return null; // cancelled
    final n = int.tryParse(v.trim());
    final inRange = n != null &&
        (min == null || n >= min) &&
        (max == null || n <= max);
    if (inRange) return n;
    currentHint = 'Invalid — enter a number'
        '${min != null ? ' ≥ $min' : ''}${max != null ? ' ≤ $max' : ''}';
    currentInitial = v;
    if (!context.mounted) return null;
  }
}

String _matcherLabel(StatusRule r) {
  if (r.statusClass != null) return '${r.statusClass}xx';
  return r.status == 0 ? 'any' : '${r.status}';
}

String _actionLabel(Workflow workflow, StepAction a) => switch (a) {
      StepAction_Continue() => 'continue',
      StepAction_Stop() => 'stop (success)',
      StepAction_Fail() => 'fail',
      StepAction_Goto(stepId: final id) => 'goto: ${_stepName(workflow, id)}',
      StepAction_Retry(:final maxAttempts, :final delayMs) =>
        'retry ×$maxAttempts (${delayMs}ms)',
    };

String _stepName(Workflow workflow, String id) {
  for (final s in workflow.steps) {
    if (s.id == id) return s.name;
  }
  for (final s in workflow.teardown) {
    if (s.id == id) return s.name;
  }
  return id;
}

Future<StepAction?> _pickAction(BuildContext context, Workflow workflow) async {
  final picked = await showStudioPicker<StepAction>(
    context,
    title: 'Then…',
    icon: CupertinoIcons.arrow_branch,
    options: [
      (const StepAction.continue_(), 'Continue to next step'),
      (const StepAction.stop(), 'Stop (mark success)'),
      (const StepAction.fail(), 'Fail workflow'),
      (
        StepAction.retry(
            maxAttempts: 3,
            delayMs: BigInt.from(1000),
            backoff: RetryBackoff.exponential),
        'Retry this step…',
      ),
      for (final s in workflow.steps)
        (StepAction.goto(stepId: s.id), 'Go to: ${s.name}'),
    ],
  );
  // Retry is configurable: follow up for attempts, delay and backoff.
  if (picked is StepAction_Retry && context.mounted) {
    final maxAttempts = await _promptInt(
      context,
      title: 'Max attempts',
      hint: '3',
      initial: '3',
      min: 1,
    );
    if (maxAttempts == null) return null;
    if (!context.mounted) return null;
    final delayMs = await _promptInt(
      context,
      title: 'Delay between attempts (ms)',
      hint: '1000',
      initial: '1000',
      min: 0,
    );
    if (delayMs == null) return null;
    if (!context.mounted) return null;
    final backoff = await showStudioPicker<RetryBackoff>(
      context,
      title: 'Backoff',
      options: const [
        (RetryBackoff.exponential, 'Exponential (delay doubles, capped at 30s)'),
        (RetryBackoff.fixed, 'Fixed (same delay every time)'),
      ],
    );
    if (backoff == null) return null;
    return StepAction.retry(
        maxAttempts: maxAttempts,
        delayMs: BigInt.from(delayMs),
        backoff: backoff);
  }
  return picked;
}

// ---------------------------------------------------------------------------
// Condition / assertion / set editors
// ---------------------------------------------------------------------------

String _conditionLabel(Condition c) {
  final op = switch (c.op) {
    ConditionOp.exists => 'exists',
    ConditionOp.notExists => 'not exists',
    ConditionOp.empty => 'empty',
    ConditionOp.notEmpty => 'not empty',
    ConditionOp.eq => '=',
    ConditionOp.ne => '≠',
    ConditionOp.gt => '>',
    ConditionOp.gte => '≥',
    ConditionOp.lt => '<',
    ConditionOp.lte => '≤',
    ConditionOp.contains => 'contains',
    ConditionOp.notContains => 'not contains',
    ConditionOp.matches => 'matches',
  };
  final value = c.value;
  return value == null || value.isEmpty
      ? '${c.path} $op'
      : '${c.path} $op $value';
}

/// Human-readable operator labels for pickers (docs use snake_case;
/// users read words).
String _opLabel(ConditionOp op) => switch (op) {      ConditionOp.exists => 'exists',
      ConditionOp.notExists => 'does not exist',
      ConditionOp.empty => 'is empty',
      ConditionOp.notEmpty => 'is not empty',
      ConditionOp.eq => 'equals',
      ConditionOp.ne => 'does not equal',
      ConditionOp.gt => 'is greater than',
      ConditionOp.gte => 'is greater than or equal to',
      ConditionOp.lt => 'is less than',
      ConditionOp.lte => 'is less than or equal to',
      ConditionOp.contains => 'contains',
      ConditionOp.notContains => 'does not contain',
      ConditionOp.matches => 'matches regex',
    };

const _opsWithValue = {
  ConditionOp.eq,
  ConditionOp.ne,
  ConditionOp.gt,
  ConditionOp.gte,
  ConditionOp.lt,
  ConditionOp.lte,
  ConditionOp.contains,
  ConditionOp.notContains,
  ConditionOp.matches,
};

/// One-dialog condition editor: path, operator, value (when the operator
/// needs one) and — for condition branches — the action. Replaces the old
/// four-dialog prompt chain.
class _ConditionEditDialog extends StatefulWidget {
  final Workflow workflow;
  final String title;

  /// Prefill for editing an existing condition.
  final Condition? initialCondition;
  final StepAction? initialAction;

  /// Whether the dialog collects an action (condition branches) or just
  /// the condition (assertions, run_if).
  final bool includeAction;

  final void Function([(Condition, StepAction?)? value]) close;

  const _ConditionEditDialog({
    required this.workflow,
    required this.title,
    required this.close,
    this.initialCondition,
    this.initialAction,
    this.includeAction = true,
  });

  @override
  State<_ConditionEditDialog> createState() => _ConditionEditDialogState();
}

class _ConditionEditDialogState extends State<_ConditionEditDialog> {
  late final TextEditingController _path =
      TextEditingController(text: widget.initialCondition?.path ?? '');
  late final TextEditingController _value =
      TextEditingController(text: widget.initialCondition?.value ?? '');
  late ConditionOp _op = widget.initialCondition?.op ?? ConditionOp.eq;
  StepAction? _action;

  @override
  void initState() {
    super.initState();
    _action = widget.initialAction ??
        (widget.includeAction ? const StepAction.continue_() : null);
  }

  @override
  void dispose() {
    _path.dispose();
    _value.dispose();
    super.dispose();
  }

  bool get _valid =>
      _path.text.trim().isNotEmpty &&
      (!_opsWithValue.contains(_op) || _value.text.isNotEmpty) &&
      (!widget.includeAction || _action != null);

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    return StudioModal(
      title: widget.title,
      width: 440,
      onClose: () => widget.close(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Path', style: t.sectionLabelStyle),
          const SizedBox(height: 4),
          StudioField(
            controller: _path,
            hint: 'body.status  ·  var.pool_id  ·  header.x-request-id',
            mono: true,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          Text('Operator', style: t.sectionLabelStyle),
          const SizedBox(height: 4),
          StudioButton(
            label: _opLabel(_op),
            kind: StudioButtonKind.ghost,
            icon: CupertinoIcons.chevron_down,
            onPressed: () async {
              final op = await showStudioPicker<ConditionOp>(
                context,
                title: 'Operator',
                options: [for (final o in ConditionOp.values) (o, _opLabel(o))],
              );
              if (op != null) setState(() => _op = op);
            },
          ),
          if (_opsWithValue.contains(_op)) ...[
            const SizedBox(height: 10),
            Text('Compare against', style: t.sectionLabelStyle),
            const SizedBox(height: 4),
            StudioField(
              controller: _value,
              hint: _op == ConditionOp.matches ? 'regex' : 'value',
              mono: true,
              onChanged: (_) => setState(() {}),
            ),
          ],
          if (widget.includeAction) ...[
            const SizedBox(height: 10),
            Text('Then', style: t.sectionLabelStyle),
            const SizedBox(height: 4),
            StudioButton(
              label: _actionLabel(widget.workflow,
                  _action ?? const StepAction.continue_()),
              kind: StudioButtonKind.ghost,
              icon: CupertinoIcons.chevron_down,
              onPressed: () async {
                final action = await _pickAction(context, widget.workflow);
                if (action != null) setState(() => _action = action);
              },
            ),
          ],
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              StudioButton(
                label: 'Cancel',
                kind: StudioButtonKind.ghost,
                onPressed: () => widget.close(),
              ),
              const SizedBox(width: 8),
              StudioButton(
                label: 'Save',
                kind: StudioButtonKind.primary,
                onPressed: !_valid
                    ? null
                    : () => widget.close((
                          Condition(
                            path: _path.text.trim(),
                            op: _op,
                            value: _opsWithValue.contains(_op)
                                ? _value.text
                                : null,
                          ),
                          _action,
                        )),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConditionEditor extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _ConditionEditor({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(List<ConditionRule> conditions) =>
        _updateStep(store, workflow, step.id, (s) => _copyStep(s, conditions: conditions));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('CONDITIONS', style: t.sectionLabelStyle),
            const Spacer(),
            StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'Add condition branch',
              size: 22,
              onTap: () async {
                final result =
                    await showStudioOverlay<(Condition, StepAction?)>(
                  context,
                  (_, close) => _ConditionEditDialog(
                    workflow: workflow,
                    title: 'Add condition branch',
                    close: close,
                  ),
                );
                if (result == null) return;
                await update([
                  ...step.conditions,
                  ConditionRule(when: result.$1, action: result.$2!),
                ]);
              },
            ),
          ],
        ),
        if (step.conditions.isEmpty)
          Text(
            'Evaluated before status rules; first match wins.',
            style: TextStyle(color: t.textMuted, fontSize: 10.5),
          )
        else
          for (final r in step.conditions)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        // Edit: reopen the single-dialog editor prefilled.
                        final result =
                            await showStudioOverlay<(Condition, StepAction?)>(
                          context,
                          (_, close) => _ConditionEditDialog(
                            workflow: workflow,
                            title: 'Edit condition branch',
                            initialCondition: r.when,
                            initialAction: r.action,
                            close: close,
                          ),
                        );
                        if (result == null) return;
                        await update([
                          for (final x in step.conditions)
                            x == r
                                ? ConditionRule(
                                    when: result.$1, action: result.$2!)
                                : x,
                        ]);
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(
                          '${_conditionLabel(r.when)}  →  ${_actionLabel(workflow, r.action)}',
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontFamily: t.monoFontFamily,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.xmark,
                    size: 18,
                    onTap: () async {
                      await update([
                        for (final x in step.conditions)
                          if (x != r) x,
                      ]);
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _AssertionEditor extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _AssertionEditor({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(List<Assertion> expect) =>
        _updateStep(store, workflow, step.id, (s) => _copyStep(s, expect: expect));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('ASSERT', style: t.sectionLabelStyle),
            const Spacer(),
            StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'Add assertion',
              size: 22,
              onTap: () async {
                final result =
                    await showStudioOverlay<(Condition, StepAction?)>(
                  context,
                  (_, close) => _ConditionEditDialog(
                    workflow: workflow,
                    title: 'Add assertion',
                    includeAction: false,
                    close: close,
                  ),
                );
                if (result == null) return;
                await update([
                  ...step.expect,
                  Assertion(
                      path: result.$1.path,
                      op: result.$1.op,
                      value: result.$1.value),
                ]);
              },
            ),
          ],
        ),
        if (step.expect.isEmpty)
          Text(
            'A failed assertion fails the step.',
            style: TextStyle(color: t.textMuted, fontSize: 10.5),
          )
        else
          for (final a in step.expect)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        // Edit: reopen the single-dialog editor prefilled.
                        final result =
                            await showStudioOverlay<(Condition, StepAction?)>(
                          context,
                          (_, close) => _ConditionEditDialog(
                            workflow: workflow,
                            title: 'Edit assertion',
                            initialCondition: Condition(
                                path: a.path, op: a.op, value: a.value),
                            includeAction: false,
                            close: close,
                          ),
                        );
                        if (result == null) return;
                        await update([
                          for (final x in step.expect)
                            x == a
                                ? Assertion(
                                    path: result.$1.path,
                                    op: result.$1.op,
                                    value: result.$1.value,
                                    message: x.message,
                                  )
                                : x,
                        ]);
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(
                          _conditionLabel(
                              Condition(path: a.path, op: a.op, value: a.value)),
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontFamily: t.monoFontFamily,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.xmark,
                    size: 18,
                    onTap: () async {
                      await update([
                        for (final x in step.expect)
                          if (x != a) x,
                      ]);
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _SetEditor extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _SetEditor({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(List<SetVariable> set_) =>
        _updateStep(store, workflow, step.id, (s) => _copyStep(s, set_: set_));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('SET VARIABLES', style: t.sectionLabelStyle),
            const Spacer(),
            StudioIconButton(
              icon: CupertinoIcons.add,
              tooltip: 'Set a variable after this step',
              size: 22,
              onTap: () async {
                final created = await showStudioOverlay<SetVariable>(
                  context,
                  (_, close) => _SetVarEditDialog(close: close),
                );
                if (created == null) return;
                await update([...step.set_, created]);
              },
            ),
          ],
        ),
        if (step.set_.isEmpty)
          Text(
            'Set variables after a successful step.',
            style: TextStyle(color: t.textMuted, fontSize: 10.5),
          )
        else
          for (final v in step.set_)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () async {
                        // Edit: reopen the single-dialog editor prefilled.
                        final edited = await showStudioOverlay<SetVariable>(
                          context,
                          (_, close) =>
                              _SetVarEditDialog(close: close, initial: v),
                        );
                        if (edited == null) return;
                        await update([
                          for (final x in step.set_) x == v ? edited : x,
                        ]);
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(
                          '${v.name} = ${v.value}',
                          style: TextStyle(
                            color: t.textSecondary,
                            fontSize: 11,
                            fontFamily: t.monoFontFamily,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  StudioIconButton(
                    icon: CupertinoIcons.xmark,
                    size: 18,
                    onTap: () async {
                      await update([
                        for (final x in step.set_)
                          if (x != v) x,
                      ]);
                    },
                  ),
                ],
              ),
            ),
      ],
    );
  }
}


class _RunResults extends StatelessWidget {
  final WorkflowRun? run;
  final bool running;
  const _RunResults({required this.run, required this.running});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.watch<WorkflowStore>();

    // While running: live progress from the event stream.
    if (running || store.progress.steps.isNotEmpty && run == null) {
      return _LiveProgress(store: store);
    }
    final r = run;
    if (r == null) {
      return const StudioPlaceholder(
        icon: CupertinoIcons.play_circle,
        title: 'No run yet',
        subtitle: 'Run the workflow to see per-step results here.',
      );
    }
    final ok = r.status == WorkflowRunStatus.success;
    final cancelled = r.status == WorkflowRunStatus.cancelled;
    return StudioScroll(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                ok
                    ? CupertinoIcons.checkmark_circle_fill
                    : cancelled
                        ? CupertinoIcons.stop_circle_fill
                        : CupertinoIcons.xmark_circle_fill,
                size: 16,
                color: ok
                    ? t.success
                    : cancelled
                        ? t.warning
                        : t.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ok
                      ? 'Workflow succeeded'
                      : cancelled
                          ? 'Workflow cancelled'
                          : 'Workflow failed',
                  style: TextStyle(
                    color: ok
                        ? t.success
                        : cancelled
                            ? t.warning
                            : t.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (r.teardownStatus != null)
                MethodBadge(
                  label: 'teardown: ${r.teardownStatus!.name}',
                  filled: false,
                ),
            ],
          ),
          if (store.runs.length > 1) ...[
            const SizedBox(height: 8),
            _RunHistory(runs: store.runs, current: r),
          ],
          const SizedBox(height: 12),
          for (final s in r.steps)
            _StepResultCard(
              result: s,
              onTap: () => _showStepDetail(context, s),
            ),
        ],
      ),
    );
  }

  void _showStepDetail(BuildContext context, StepRunResult result) {
    showStudioOverlay<void>(
      context,
      (_, close) => _StepDetailDialog(result: result, close: close),
    );
  }
}

/// Live run progress fed by the event stream.
class _LiveProgress extends StatelessWidget {
  final WorkflowStore store;
  const _LiveProgress({required this.store});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final progress = store.progress;
    return StudioScroll(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const StudioSpinner(size: 14),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  progress.currentStepName != null
                      ? 'Running: ${progress.currentStepName}'
                      : 'Starting…',
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final s in progress.steps)
            _StepResultCard(
              result: s,
              onTap: () => showStudioOverlay<void>(
                context,
                (_, close) => _StepDetailDialog(result: s, close: close),
              ),
            ),
        ],
      ),
    );
  }
}

/// Previous runs of this workflow; tapping one loads it into the panel.
class _RunHistory extends StatelessWidget {
  final List<WorkflowRun> runs;
  final WorkflowRun current;
  const _RunHistory({required this.runs, required this.current});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();
    return SizedBox(
      height: 26,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final r in runs.take(10))
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onTap: () => store.showRun(r),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: r.id == current.id
                          ? t.secondary.withValues(alpha: 0.15)
                          : t.panelRaised,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: r.id == current.id ? t.secondary : t.borderMuted,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          r.status == WorkflowRunStatus.success
                              ? CupertinoIcons.checkmark_circle_fill
                              : r.status == WorkflowRunStatus.cancelled
                                  ? CupertinoIcons.stop_circle_fill
                                  : CupertinoIcons.xmark_circle_fill,
                          size: 10,
                          color: r.status == WorkflowRunStatus.success
                              ? t.success
                              : r.status == WorkflowRunStatus.cancelled
                                  ? t.warning
                                  : t.error,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _runTime(r.startedAt),
                          style: TextStyle(color: t.textMuted, fontSize: 10),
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
  }

  String _runTime(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final local = dt.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}:${local.second.toString().padLeft(2, '0')}';
  }
}

class _StepResultCard extends StatelessWidget {
  final StepRunResult result;
  final VoidCallback onTap;
  const _StepResultCard({required this.result, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final s = result;
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: t.panelRaised,
            borderRadius: BorderRadius.circular(t.radiusMd),
            border: Border.all(color: t.borderMuted),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (s.isTeardown) ...[
                    MethodBadge(label: 'teardown', filled: false),
                    const SizedBox(width: 6),
                  ],
                  if (s.skipped) ...[
                    MethodBadge(label: 'skipped', filled: false),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      s.stepName,
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (s.status != null) _StatusBadge(status: s.status!),
                  const SizedBox(width: 6),
                  Text(
                    '${s.timeMs}ms',
                    style: TextStyle(color: t.textMuted, fontSize: 10.5),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'action: ${s.actionTaken}',
                style: TextStyle(color: t.textMuted, fontSize: 10.5),
              ),
              if (s.assertions.isNotEmpty)
                Text(
                  '${s.assertions.where((a) => a.passed).length}/${s.assertions.length} assertions passed',
                  style: TextStyle(
                    color: s.assertions.every((a) => a.passed) ? t.success : t.error,
                    fontSize: 10.5,
                  ),
                ),
              if (s.extracted.isNotEmpty)
                for (final e in s.extracted)
                  Text(
                    '${e.name} = ${e.value}',
                    style: TextStyle(
                      color: t.secondary,
                      fontSize: 10.5,
                      fontFamily: t.monoFontFamily,
                    ),
                  ),
              if (s.error != null)
                Text(
                  s.error!,
                  style: TextStyle(color: t.error, fontSize: 10.5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A numeric HTTP status badge colored by status class (2xx green,
/// 3xx secondary, 4xx warning, 5xx red).
class _StatusBadge extends StatelessWidget {
  final int status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final c = t.statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Text(
        '$status',
        style: TextStyle(
          color: c,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          fontFamily: t.monoFontFamily,
        ),
      ),
    );
  }
}

/// Step run detail: assertions, extracted values, and the secret-masked
/// request/response snapshots.
class _StepDetailDialog extends StatelessWidget {
  final StepRunResult result;
  final void Function([void value]) close;
  const _StepDetailDialog({required this.result, required this.close});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final s = result;
    return StudioModal(
      title: s.stepName,
      width: 620,
      height: 520,
      onClose: () => close(),
      child: StudioScroll(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (s.assertions.isNotEmpty) ...[
              Text('ASSERTIONS', style: t.sectionLabelStyle),
              for (final a in s.assertions)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(
                    children: [
                      Icon(
                        a.passed
                            ? CupertinoIcons.checkmark_circle_fill
                            : CupertinoIcons.xmark_circle_fill,
                        size: 12,
                        color: a.passed ? t.success : t.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${a.path} → ${a.actual ?? '(missing)'}${a.message != null ? '  (${a.message})' : ''}',
                          style: TextStyle(color: t.textSecondary, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
            ],
            if (s.request != null) ...[
              Text('REQUEST', style: t.sectionLabelStyle),
              const SizedBox(height: 4),
              _snapshotBox(
                t,
                '${s.request!.method} ${s.request!.url}',
                [
                  for (final h in s.request!.headers)
                    if (h.enabled) '${h.key}: ${h.value}',
                  if (s.request!.body != null) '',
                  if (s.request!.body != null) s.request!.body!,
                ].join('\n'),
              ),
              const SizedBox(height: 12),
            ],
            if (s.response != null) ...[
              Text('RESPONSE', style: t.sectionLabelStyle),
              const SizedBox(height: 4),
              _snapshotBox(
                t,
                'status ${s.response!.status}',
                s.response!.body,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _snapshotBox(StudioTheme t, String title, String body) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: t.panelRaised,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: t.borderMuted),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: t.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFamily: t.monoFontFamily,
            ),
          ),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              body.length > 4000 ? '${body.substring(0, 4000)}…' : body,
              style: TextStyle(
                color: t.textSecondary,
                fontSize: 10.5,
                fontFamily: t.monoFontFamily,
              ),
            ),
          ],
        ],
      ),
    );
  }
}