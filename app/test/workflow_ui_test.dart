import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:provider/provider.dart';

import 'package:veyak/bridge/models.dart';
import 'package:veyak/state/workflow_store.dart';
import 'package:veyak/state/workspace_store.dart';
import 'package:veyak/ui/studio_ui.dart';
import 'package:veyak/widgets/workflow_editor.dart';

WorkflowStep _step(String id, String name) => WorkflowStep(
      id: id,
      name: name,
      requestId: 'r_$id',
      extract: const [],
      onStatus: const [],
      conditions: const [],
      expect: const [],
      set_: const [],
      continueOnFailure: false,
    );

Workflow _workflow({List<WorkflowStep>? steps, List<WorkflowStep>? teardown}) =>
    Workflow(
      id: 'wf1',
      workspaceId: 'w1',
      name: 'Test workflow',
      description: '',
      steps: steps ?? [_step('s1', 'Login')],
      layout: const [],
      strictVariables: true,
      timeoutSecs: BigInt.from(600),
      importScriptVars: true,
      failOnScriptTestFailure: true,
      inputs: const [],
      teardown: teardown ?? const [],
      createdAt: '2026-12-31T00:00:00Z',
      updatedAt: '2026-12-31T00:00:00Z',
    );

StepRunResult _result(String stepId, {int? status = 200, bool isTeardown = false}) =>
    StepRunResult(
      stepId: stepId,
      stepName: stepId,
      status: status,
      timeMs: PlatformInt64Util.from(10),
      extracted: const [],
      actionTaken: 'continue',
      attempt: 1,
      skipped: false,
      assertions: const [],
      isTeardown: isTeardown,
    );

WorkflowRun _run(String id, WorkflowRunStatus status) => WorkflowRun(
      id: id,
      workflowId: 'wf1',
      status: status,
      steps: const [],
      startedAt: '2026-12-31T00:00:00Z',
      finishedAt: '2026-12-31T00:00:01Z',
    );

void main() {
  group('WorkflowStore.run event handling', () {
    test('RunStarted records the run id for cancellation', () {
      final store = WorkflowStore();
      store.handleRunEvent(const WorkflowRunEvent.runStarted(runId: 'run-1'));
      expect(store.progress.runId, 'run-1');
    });

    test('StepStarted/StepFinished track the current step', () {
      final store = WorkflowStore();
      store.handleRunEvent(const WorkflowRunEvent.runStarted(runId: 'run-1'));
      store.handleRunEvent(
          const WorkflowRunEvent.stepStarted(runId: 'run-1', stepId: 's1', stepName: 'Login'));
      expect(store.progress.currentStepName, 'Login');
      store.handleRunEvent(
          WorkflowRunEvent.stepFinished(runId: 'run-1', result: _result('s1')));
      expect(store.progress.currentStepId, isNull);
      expect(store.progress.steps, hasLength(1));
    });

    test('RunFinished sets lastRun and stops the spinner', () {
      final store = WorkflowStore()
        ..running = true
        ..active = null;
      store.handleRunEvent(
          WorkflowRunEvent.runFinished(runId: 'run-1', run: _run('run-1', WorkflowRunStatus.success)));
      expect(store.running, isFalse);
      expect(store.lastRun?.id, 'run-1');
    });

    test('RunError surfaces the message and stops the spinner', () {
      final store = WorkflowStore()..running = true;
      store.handleRunEvent(
          const WorkflowRunEvent.runError(message: 'Workflow is invalid: no steps'));
      expect(store.running, isFalse);
      expect(store.error, contains('no steps'));
    });

    test('progress.clear resets all live state', () {
      final store = WorkflowStore();
      store.handleRunEvent(const WorkflowRunEvent.runStarted(runId: 'run-1'));
      store.handleRunEvent(
          const WorkflowRunEvent.stepStarted(runId: 'run-1', stepId: 's1', stepName: 'Login'));
      store.progress.clear();
      expect(store.progress.runId, isNull);
      expect(store.progress.currentStepId, isNull);
      expect(store.progress.steps, isEmpty);
    });
  });

  testWidgets('validation strip shows errors and warnings', (tester) async {
    final store = WorkflowStore()
      ..active = _workflow()
      ..validation = const [
        ValidationIssue(
          severity: ValidationSeverity.error,
          stepId: 's1',
          code: 'missing-goto-target',
          message: "Step 'Login' has a goto rule pointing at a missing step id 'ghost'",
        ),
        ValidationIssue(
          severity: ValidationSeverity.warning,
          code: 'unreachable-step',
          message: "Step 'X' can never be reached",
        ),
      ];

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: store),
            ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
          ],
          child: StudioThemeScope(
            tokens: StudioTheme.defaultDark,
            child: const Scaffold(body: WorkflowEditor()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('1 error blocks runs · 1 warning'), findsOneWidget);
  });

  testWidgets('run results show teardown badge and assertion counts',
      (tester) async {
    final store = WorkflowStore()
      ..active = _workflow()
      ..lastRun = WorkflowRun(
        id: 'run1',
        workflowId: 'wf1',
        status: WorkflowRunStatus.success,
        teardownStatus: TeardownStatus.success,
        steps: [
          StepRunResult(
            stepId: 's1',
            stepName: 'Login',
            status: 200,
            timeMs: PlatformInt64Util.from(42),
            extracted: const [],
            actionTaken: 'continue',
            attempt: 1,
            skipped: false,
            assertions: const [
              AssertionResult(path: 'status', passed: true, actual: '200'),
              AssertionResult(path: 'body.ok', passed: false, actual: 'false'),
            ],
            isTeardown: false,
          ),
          _result('td1', status: 204, isTeardown: true),
        ],
        startedAt: '2026-12-31T00:00:00Z',
        finishedAt: '2026-12-31T00:00:01Z',
      );

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: store),
            ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
          ],
          child: StudioThemeScope(
            tokens: StudioTheme.defaultDark,
            child: const Scaffold(body: WorkflowEditor()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Workflow succeeded'), findsOneWidget);
    expect(find.text('teardown: success'), findsOneWidget);
    expect(find.text('1/2 assertions passed'), findsOneWidget);
    expect(find.text('teardown'), findsWidgets);
  });

  testWidgets('graph renders the teardown lane', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = WorkflowStore()
      ..active = _workflow(
        steps: [_step('s1', 'Login'), _step('s2', 'Create')],
        teardown: [_step('td1', 'Delete volume')],
      );

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: store),
            ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
          ],
          child: StudioThemeScope(
            tokens: StudioTheme.defaultDark,
            child: const Scaffold(body: WorkflowEditor()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Delete volume'), findsOneWidget);
    expect(find.textContaining('teardown ·'), findsOneWidget);
  });
testWidgets('adding an on-status rule shows it in the inspector', (tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final store = _FakeWorkflowStore()..active = _workflow();

  await tester.pumpWidget(
    CupertinoApp(
      theme: StudioTheme.defaultDark.toCupertinoThemeData(),
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<WorkflowStore>.value(value: store),
          ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
        ],
        child: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: const Scaffold(body: WorkflowEditor()),
        ),
      ),
    ),
  );
  await tester.pump();

  // Select the step node.
  await tester.tap(find.text('Login'));
  await tester.pump();

  // Tap the ON STATUS section's add button.
  expect(find.text('ON STATUS'), findsOneWidget);
  final onStatusRow = find
      .ancestor(of: find.text('ON STATUS'), matching: find.byType(Row))
      .first;
  await tester.tap(find.descendant(
      of: onStatusRow, matching: find.byIcon(CupertinoIcons.add)));
  await tester.pump();

  // Enter the status code in the prompt and confirm.
  await tester.enterText(find.byType(EditableText).last, '200');
  await tester.tap(find.text('Next'));
  await tester.pump();

  // Pick the action from the picker.
  await tester.tap(find.text('Stop (mark success)'));
  await tester.pump();

  // The rule appears in the inspector and on the store's workflow.
  expect(find.textContaining('stop (success)'), findsWidgets);
  expect(store.active!.steps[0].onStatus, hasLength(1));
  expect(store.active!.steps[0].onStatus[0].status, 200);
  expect(store.active!.steps[0].onStatus[0].action, isA<StepAction_Stop>());
});

testWidgets('adding a condition branch shows it in the inspector', (tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final store = _FakeWorkflowStore()..active = _workflow();

  await tester.pumpWidget(
    CupertinoApp(
      theme: StudioTheme.defaultDark.toCupertinoThemeData(),
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<WorkflowStore>.value(value: store),
          ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
        ],
        child: StudioThemeScope(
          tokens: StudioTheme.defaultDark,
          child: const Scaffold(body: WorkflowEditor()),
        ),
      ),
    ),
  );
  await tester.pump();

  await tester.tap(find.text('Login'));
  await tester.pump();

  final conditionsRow = find
      .ancestor(of: find.text('CONDITIONS'), matching: find.byType(Row))
      .first;
  await tester.tap(find.descendant(
      of: conditionsRow, matching: find.byIcon(CupertinoIcons.add)));
  await tester.pump();

  // Single-dialog editor: path field, value field (eq is the default
  // operator), Save.
  await tester.enterText(find.byType(EditableText).first, 'body.status');
  await tester.pump();
  await tester.enterText(find.byType(EditableText).last, 'available');
  await tester.pump();
  await tester.tap(find.text('Save'));
  await tester.pump();

  expect(find.textContaining('body.status = available'), findsWidgets);
  expect(store.active!.steps[0].conditions, hasLength(1));
  expect(store.active!.steps[0].conditions[0].when.op, ConditionOp.eq);
});
  testWidgets('step reorder buttons swap execution order', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = _FakeWorkflowStore()
      ..active = _workflow(steps: [_step('s1', 'Login'), _step('s2', 'Create')]);

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: store),
            ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
          ],
          child: StudioThemeScope(
            tokens: StudioTheme.defaultDark,
            child: const Scaffold(body: WorkflowEditor()),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Login'));
    await tester.pump();
    await tester.tap(find.byIcon(CupertinoIcons.arrow_down));
    await tester.pump();

    expect(store.active!.steps.map((s) => s.id).toList(), ['s2', 's1']);
  });

  testWidgets('error strip shows store errors and dismisses', (tester) async {
    final store = _FakeWorkflowStore()
      ..active = _workflow()
      ..error = 'Workflow is invalid: no steps';

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: store),
            ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
          ],
          child: StudioThemeScope(
            tokens: StudioTheme.defaultDark,
            child: const Scaffold(body: WorkflowEditor()),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Workflow is invalid: no steps'), findsOneWidget);
    final strip = find.ancestor(
        of: find.text('Workflow is invalid: no steps'),
        matching: find.byType(Row)).first;
    await tester.tap(find.descendant(
        of: strip, matching: find.byIcon(CupertinoIcons.xmark)));
    await tester.pump();
    expect(store.error, isNull);
    expect(find.text('Workflow is invalid: no steps'), findsNothing);
  });

  testWidgets('run button is disabled while error-severity issues exist',
      (tester) async {
    final store = _FakeWorkflowStore()
      ..active = _workflow()
      ..validation = const [
        ValidationIssue(
          severity: ValidationSeverity.error,
          stepId: 's1',
          code: 'missing-goto-target',
          message: 'goto points at a missing step',
        ),
      ];

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: store),
            ChangeNotifierProvider<WorkspaceStore>.value(value: WorkspaceStore()),
          ],
          child: StudioThemeScope(
            tokens: StudioTheme.defaultDark,
            child: const Scaffold(body: WorkflowEditor()),
          ),
        ),
      ),
    );
    await tester.pump();

    // The Run workflow button exists but is disabled.
    final button = tester.widget<StudioButton>(
        find.widgetWithText(StudioButton, 'Run workflow'));
    expect(button.onPressed, isNull);
  });
}

class Scaffold extends StatelessWidget {
  final Widget body;
  const Scaffold({super.key, required this.body});

  @override
  Widget build(BuildContext context) => body;
}

/// Store whose save applies locally (no Rust bridge in tests).
class _FakeWorkflowStore extends WorkflowStore {
  @override
  Future<void> save(Workflow workflow) async {
    active = workflow;
    notifyListeners();
  }

  @override
  Future<void> refreshValidation() async {}
}
