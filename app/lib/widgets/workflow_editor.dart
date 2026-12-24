import 'package:provider/provider.dart';

import '../bridge/models.dart';
import '../state/workflow_store.dart';
import '../state/workspace_store.dart';
import '../ui/studio_ui.dart';
import '../utils/request_helpers.dart';

/// Workflow editor — an ordered chain of request steps with status-code
/// branching and variable extraction between steps.
///
/// Example: login → create pool → create volume → assign volume to user,
/// where each step extracts values (token, pool id, volume id) from its
/// response for later steps to use via `{{variable}}` interpolation.
class WorkflowEditor extends StatelessWidget {
  const WorkflowEditor({super.key});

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header: name + run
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
                label: store.running ? 'Running…' : 'Run workflow',
                icon: CupertinoIcons.play_fill,
                kind: StudioButtonKind.primary,
                busy: store.running,
                onPressed: store.running
                    ? null
                    : () => store.run(workflow.workspaceId, workflow.id),
              ),
            ],
          ),
        ),
        Container(height: 1, color: t.borderMuted),
        // Steps + results
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Steps
              Expanded(
                flex: 3,
                child: StudioScroll(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < workflow.steps.length; i++) ...[
                        _StepCard(
                          step: workflow.steps[i],
                          index: i,
                          workflow: workflow,
                          run: store.lastRun,
                        ),
                        if (i < workflow.steps.length - 1)
                          Center(
                            child: Icon(CupertinoIcons.arrow_down,
                                size: 14, color: t.textMuted),
                          ),
                      ],
                      const SizedBox(height: 8),
                      StudioButton(
                        label: 'Add step',
                        icon: CupertinoIcons.add,
                        kind: StudioButtonKind.ghost,
                        onPressed: () => _addStep(context, store, ws, workflow),
                      ),
                    ],
                  ),
                ),
              ),
              Container(width: 1, color: t.borderMuted),
              // Run results
              Expanded(
                flex: 2,
                child: _RunResults(run: store.lastRun, running: store.running),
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
  ) async {
    // Pick a request from the active collection tree.
    final requests = <RequestItem>[];
    final tree = ws.activeCollectionTree;
    if (tree != null) {
      void walk(List<FolderNode> nodes) {
        for (final n in nodes) {
          requests.addAll(n.requests);
          walk(n.children);
        }
      }

      requests.addAll(tree.requests);
      walk(tree.folders);
    }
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
    final steps = List<WorkflowStep>.from(workflow.steps)
      ..add(WorkflowStep(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: requestName(chosen),
        requestId: requestId(chosen),
        extract: const [],
        onStatus: const [],
      ));
    await store.save(_copyWorkflow(workflow, steps: steps));
  }
}

Workflow _copyWorkflow(Workflow w, {List<WorkflowStep>? steps}) {
  return Workflow(
    id: w.id,
    workspaceId: w.workspaceId,
    name: w.name,
    description: w.description,
    steps: steps ?? w.steps,
    createdAt: w.createdAt,
    updatedAt: w.updatedAt,
  );
}

class _StepCard extends StatelessWidget {
  final WorkflowStep step;
  final int index;
  final Workflow workflow;
  final WorkflowRun? run;

  const _StepCard({
    required this.step,
    required this.index,
    required this.workflow,
    required this.run,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();
    final stepRun = run?.steps.where((s) => s.stepId == step.id).firstOrNull;

    Color border = t.borderMuted;
    if (stepRun != null) {
      border = stepRun.error != null
          ? t.error
          : (stepRun.status != null && stepRun.status! < 400)
              ? t.success
              : t.warning;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(t.radiusMd),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: t.primary.withAlpha(28),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: t.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  step.name,
                  style: TextStyle(
                    color: t.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (stepRun?.status != null)
                MethodBadge(label: '${stepRun!.status}', filled: true),
              StudioIconButton(
                icon: CupertinoIcons.trash,
                tooltip: 'Remove step',
                onTap: () async {
                  final steps = List<WorkflowStep>.from(workflow.steps)
                    ..removeWhere((s) => s.id == step.id);
                  await store.save(_copyWorkflow(workflow, steps: steps));
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Extraction rules
          _ExtractionEditor(step: step, workflow: workflow),
          const SizedBox(height: 6),
          // Status rules
          _StatusRuleEditor(step: step, workflow: workflow),
          if (stepRun?.error != null) ...[
            const SizedBox(height: 6),
            Text(
              stepRun!.error!,
              style: TextStyle(color: t.error, fontSize: 11),
            ),
          ],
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

    Future<void> update(List<StepExtraction> extract) async {
      final steps = [
        for (final s in workflow.steps)
          s.id == step.id
              ? WorkflowStep(
                  id: s.id,
                  name: s.name,
                  requestId: s.requestId,
                  extract: extract,
                  onStatus: s.onStatus,
                )
              : s,
      ];
      await store.save(_copyWorkflow(workflow, steps: steps));
    }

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
                final from = await showStudioPrompt(
                  context,
                  title: 'Extract from response',
                  hint: 'body.token  ·  body.data.id  ·  header.Authorization',
                  confirmLabel: 'Next',
                );
                if (from == null || from.trim().isEmpty) return;
                final to = await showStudioPrompt(
                  context,
                  title: 'Into variable',
                  hint: 'token',
                  confirmLabel: 'Add',
                );
                if (to == null || to.trim().isEmpty) return;
                await update([
                  ...step.extract,
                  StepExtraction(from: from.trim(), to: to.trim()),
                ]);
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
                    child: Text(
                      '${e.from}  →  {{${e.to}}}',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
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

class _StatusRuleEditor extends StatelessWidget {
  final WorkflowStep step;
  final Workflow workflow;
  const _StatusRuleEditor({required this.step, required this.workflow});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final store = context.read<WorkflowStore>();

    Future<void> update(List<StatusRule> rules) async {
      final steps = [
        for (final s in workflow.steps)
          s.id == step.id
              ? WorkflowStep(
                  id: s.id,
                  name: s.name,
                  requestId: s.requestId,
                  extract: s.extract,
                  onStatus: rules,
                )
              : s,
      ];
      await store.save(_copyWorkflow(workflow, steps: steps));
    }

    String actionLabel(StepAction a) => switch (a) {
          StepAction_Continue() => 'continue',
          StepAction_Stop() => 'stop (success)',
          StepAction_Fail() => 'fail',
          StepAction_Goto(stepId: final id) => 'goto: ${_stepName(id)}',
        };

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
                final status = await showStudioPrompt(
                  context,
                  title: 'When status is',
                  hint: '200  ·  401  ·  0 = any',
                  confirmLabel: 'Next',
                );
                if (status == null) return;
                final code = int.tryParse(status.trim()) ?? 0;
                final action = await _pickAction(context, workflow);
                if (action == null) return;
                await update([
                  ...step.onStatus,
                  StatusRule(status: code, action: action),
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
                    child: Text(
                      '${r.status == 0 ? 'any' : r.status}  →  ${actionLabel(r.action)}',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 11,
                        fontFamily: 'monospace',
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

  String _stepName(String id) {
    for (final s in workflow.steps) {
      if (s.id == id) return s.name;
    }
    return id;
  }
}

Future<StepAction?> _pickAction(BuildContext context, Workflow workflow) async {
  StepAction? picked;
  showStudioMenu(
    context,
    [
      StudioMenuItem(
        label: 'Continue to next step',
        icon: CupertinoIcons.arrow_right,
        onTap: () => picked = const StepAction.continue_(),
      ),
      StudioMenuItem(
        label: 'Stop (mark success)',
        icon: CupertinoIcons.checkmark_circle,
        onTap: () => picked = const StepAction.stop(),
      ),
      StudioMenuItem(
        label: 'Fail workflow',
        icon: CupertinoIcons.xmark_circle,
        onTap: () => picked = const StepAction.fail(),
      ),
      const StudioMenuItem.divider(),
      for (final s in workflow.steps)
        StudioMenuItem(
          label: 'Go to: ${s.name}',
          icon: CupertinoIcons.arrow_turn_down_left,
          onTap: () => picked = StepAction.goto(stepId: s.id),
        ),
    ],
  );
  return picked;
}

class _RunResults extends StatelessWidget {
  final WorkflowRun? run;
  final bool running;
  const _RunResults({required this.run, required this.running});

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    if (running) {
      return const Center(child: StudioSpinner(size: 20));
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
    return StudioScroll(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                ok ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.xmark_circle_fill,
                size: 16,
                color: ok ? t.success : t.error,
              ),
              const SizedBox(width: 8),
              Text(
                ok ? 'Workflow succeeded' : 'Workflow failed',
                style: TextStyle(
                  color: ok ? t.success : t.error,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final s in r.steps)
            Container(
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
                      if (s.status != null)
                        MethodBadge(label: '${s.status}', filled: true),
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
                  if (s.extracted.isNotEmpty)
                    for (final e in s.extracted)
                      Text(
                        '${e.name} = ${e.value}',
                        style: TextStyle(
                          color: t.secondary,
                          fontSize: 10.5,
                          fontFamily: 'monospace',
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
        ],
      ),
    );
  }
}
