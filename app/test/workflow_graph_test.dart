import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';
import 'package:provider/provider.dart';

import 'package:veyak/bridge/models.dart';
import 'package:veyak/state/workflow_store.dart';
import 'package:veyak/state/workspace_store.dart';
import 'package:veyak/ui/studio_ui.dart';
import 'package:veyak/widgets/workflow_editor.dart';

ApiRequest _req(String id, String name, HttpMethod method) => ApiRequest(
      id: id,
      collectionId: 'c1',
      sortOrder: PlatformInt64Util.from(0),
      name: name,
      method: method,
      url: 'https://api.example.com/$id',
      params: const [],
      headers: const [],
      cookies: const [],
      auth: const AuthConfig(authType: AuthType.none),
      body: const RequestBody(),
    );

void main() {
  testWidgets('workflow graph renders nodes, labeled edges and terminals',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final requests = [
      _req('r_login', 'Login', HttpMethod.post),
      _req('r_pool', 'Create pool', HttpMethod.post),
      _req('r_volume', 'Create volume', HttpMethod.post),
      _req('r_assign', 'Assign volume to user', HttpMethod.post),
    ];

    final wsStore = WorkspaceStore()
      ..activeWorkspaceId = 'w1'
      ..activeCollectionTree = CollectionTree(
        collection: Collection(
          id: 'c1',
          workspaceId: 'w1',
          name: 'Infra',
          sortOrder: PlatformInt64Util.from(0),
        ),
        folders: const [],
        requests: [for (final r in requests) RequestItem.http(r)],
      );

    final workflow = Workflow(
      id: 'wf1',
      workspaceId: 'w1',
      name: 'Provision volume for user',
      description: 'login → pool → volume → assign',
      steps: [
        WorkflowStep(
          id: 's1',
          name: 'Login',
          requestId: 'r_login',
          extract: [StepExtraction(from: 'body.token', to: 'token', secret: true, required_: true)],
          onStatus: [],
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
        ),
        WorkflowStep(
          id: 's2',
          name: 'Create pool',
          requestId: 'r_pool',
          extract: [StepExtraction(from: 'body.id', to: 'pool_id', secret: false, required_: true)],
          onStatus: [
            StatusRule(
              status: 401,
              action: StepAction.goto(stepId: 's1'),
            ),
          ],
          conditions: const [],
          expect: const [],
          set_: const [],
          continueOnFailure: false,
        ),
        WorkflowStep(
          id: 's3',
          name: 'Create volume',
          requestId: 'r_volume',
          extract: [StepExtraction(from: 'body.id', to: 'volume_id', secret: false, required_: true)],
          onStatus: [
            StatusRule(status: 200, action: StepAction.continue_()),
            StatusRule(
              status: 401,
              action: StepAction.goto(stepId: 's1'),
            ),
          ],
          conditions: const [],
          expect: const [],
          set_: const [],
          continueOnFailure: false,
        ),
        WorkflowStep(
          id: 's4',
          name: 'Assign volume to user',
          requestId: 'r_assign',
          extract: [],
          onStatus: [
            StatusRule(status: 201, action: StepAction.stop()),
            StatusRule(status: 0, action: StepAction.fail()),
          ],
          conditions: const [],
          expect: const [],
          set_: const [],
          continueOnFailure: false,
        ),
      ],
      layout: [],
      strictVariables: true,
      timeoutSecs: BigInt.from(600),
      importScriptVars: true,
      failOnScriptTestFailure: true,
      inputs: const [],
      teardown: const [],
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    final wfStore = WorkflowStore()
      ..workflows = [workflow]
      ..active = workflow
      ..lastRun = WorkflowRun(
        id: 'run1',
        workflowId: 'wf1',
        status: WorkflowRunStatus.success,
        steps: [
          StepRunResult(
            stepId: 's1',
            stepName: 'Login',
            status: 200,
            timeMs: PlatformInt64Util.from(42),
            extracted: const [ExtractedValue(name: 'token', value: 'abc', secret: true)],
            actionTaken: 'continue',
            attempt: 1,
            skipped: false,
            assertions: const [],
            isTeardown: false,
        ),
          StepRunResult(
            stepId: 's2',
            stepName: 'Create pool',
            status: 200,
            timeMs: PlatformInt64Util.from(87),
            extracted: const [ExtractedValue(name: 'pool_id', value: '7', secret: false)],
            actionTaken: 'continue',
            attempt: 1,
            skipped: false,
            assertions: const [],
            isTeardown: false,
        ),
        ],
        startedAt: '2026-12-24T00:00:00Z',
        finishedAt: '2026-12-24T00:00:01Z',
      );

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: wfStore),
            ChangeNotifierProvider<WorkspaceStore>.value(value: wsStore),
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
    expect(find.text('Provision volume for user'), findsOneWidget);
    expect(find.text('Create volume'), findsOneWidget);
    expect(find.text('Success'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.text('START'), findsOneWidget);
  });

  testWidgets('dragging a node moves it and offers layout reset',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final wsStore = WorkspaceStore()
      ..activeWorkspaceId = 'w1'
      ..activeCollectionTree = CollectionTree(
        collection: Collection(
          id: 'c1',
          workspaceId: 'w1',
          name: 'Infra',
          sortOrder: PlatformInt64Util.from(0),
        ),
        folders: const [],
        requests: [RequestItem.http(_req('r_login', 'Login', HttpMethod.post))],
      );

    final workflow = Workflow(
      id: 'wf1',
      workspaceId: 'w1',
      name: 'Two steps',
      description: '',
      steps: [
        WorkflowStep(
          id: 's1',
          name: 'Login',
          requestId: 'r_login',
          extract: [],
          onStatus: [],
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
        ),
        WorkflowStep(
          id: 's2',
          name: 'Next',
          requestId: 'r_login',
          extract: [],
          onStatus: [],
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
        ),
      ],
      layout: [],
      strictVariables: true,
      timeoutSecs: BigInt.from(600),
      importScriptVars: true,
      failOnScriptTestFailure: true,
      inputs: const [],
      teardown: const [],
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    final wfStore = WorkflowStore()
      ..workflows = [workflow]
      ..active = workflow;

    await tester.pumpWidget(
      CupertinoApp(
        theme: StudioTheme.defaultDark.toCupertinoThemeData(),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<WorkflowStore>.value(value: wfStore),
            ChangeNotifierProvider<WorkspaceStore>.value(value: wsStore),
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

    // No manual positions yet → no reset button.
    expect(find.text('Reset layout'), findsNothing);

    final node = find.text('Login');
    final before = tester.getTopLeft(node);
    await tester.drag(node, const Offset(60, 40));
    await tester.pump();
    final after = tester.getTopLeft(node);
    expect(after.dx, greaterThan(before.dx + 30));
    expect(after.dy, greaterThan(before.dy + 20));

    // Drag ended → positions persisted (save fails silently without the
    // Rust bridge in tests) and the reset affordance appears.
    await tester.pump();
    expect(find.text('Reset layout'), findsOneWidget);
  });
}

class Scaffold extends StatelessWidget {
  final Widget body;
  const Scaffold({super.key, required this.body});

  @override
  Widget build(BuildContext context) => body;
}
