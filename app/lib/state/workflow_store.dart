import 'dart:async';

import 'package:flutter/foundation.dart';

import '../bridge/api.dart' as api;
import '../bridge/models.dart';

/// Which list the sidebar shows: the request tree or the workspace's
/// workflows.
enum SidebarMode { requests, workflows }

/// Live progress of the currently-running workflow, fed by
/// `runWorkflowStream` events.
class RunProgress {
  String? runId;
  String? currentStepId;
  String? currentStepName;

  /// Step results as they arrive (one entry per visit, in order).
  final List<StepRunResult> steps = [];

  void clear() {
    runId = null;
    currentStepId = null;
    currentStepName = null;
    steps.clear();
  }
}

/// State for the Workflows feature: the workspace's workflow list, the
/// workflow open in the editor, live run progress, and run history.
class WorkflowStore extends ChangeNotifier {
  List<Workflow> workflows = const [];
  Workflow? active;
  WorkflowRun? lastRun;
  bool running = false;
  String? error;
  SidebarMode sidebarMode = SidebarMode.requests;
  String? _loadedWorkspaceId;

  /// Live progress of the active run (empty when idle).
  final RunProgress progress = RunProgress();

  /// Validation issues for the active workflow, refreshed on open/save.
  List<ValidationIssue> validation = const [];

  /// Recorded runs of the active workflow, newest first.
  List<WorkflowRun> runs = const [];

  StreamSubscription<WorkflowRunEvent>? _runSub;

  void setSidebarMode(SidebarMode mode) {
    if (sidebarMode == mode) return;
    sidebarMode = mode;
    notifyListeners();
  }

  /// Loads workflows once per workspace; safe to call from build.
  void ensureLoaded(String? workspaceId) {
    if (workspaceId == null || workspaceId == _loadedWorkspaceId) return;
    _loadedWorkspaceId = workspaceId;
    load(workspaceId);
  }

  Future<void> load(String workspaceId) async {
    try {
      workflows = await api.listWorkflows(workspaceid: workspaceId);
      error = null;
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  Future<Workflow> create(String workspaceId, String name) async {
    final now = DateTime.now().toIso8601String();
    final workflow = await api.saveWorkflow(
      workflow: Workflow(
        id: '',
        workspaceId: workspaceId,
        name: name,
        description: '',
        steps: const [],
        layout: const [],
        strictVariables: true,
        timeoutSecs: BigInt.from(600),
        importScriptVars: true,
        failOnScriptTestFailure: true,
        inputs: const [],
        teardown: const [],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await load(workspaceId);
    active = workflow;
    notifyListeners();
    return workflow;
  }

  Future<void> open(String workspaceId, String workflowId) async {
    // Clear state from any previously-open workflow so its run results
    // never bleed into this one's view.
    lastRun = null;
    progress.clear();
    validation = const [];
    runs = const [];
    try {
      active = await api.getWorkflow(
          workspaceid: workspaceId, workflowid: workflowId);
      error = null;
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
    await Future.wait([refreshValidation(), refreshRuns()]);
  }

  Future<void> save(Workflow workflow) async {
    try {
      active = await api.saveWorkflow(workflow: workflow);
      await load(workflow.workspaceId);
      error = null;
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
    await refreshValidation();
  }

  Future<void> delete(String workspaceId, String workflowId) async {
    try {
      await api.deleteWorkflow(workspaceid: workspaceId, workflowid: workflowId);
      if (active?.id == workflowId) active = null;
      await load(workspaceId);
      error = null;
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  /// Re-validate the active workflow (called on open and after saves).
  Future<void> refreshValidation() async {
    final wf = active;
    if (wf == null) {
      validation = const [];
      return;
    }
    try {
      validation = await api.validateWorkflow(
          workspaceid: wf.workspaceId, workflowid: wf.id);
    } catch (_) {
      validation = const [];
    }
    notifyListeners();
  }

  /// Reload the run history of the active workflow.
  Future<void> refreshRuns() async {
    final wf = active;
    if (wf == null) {
      runs = const [];
      return;
    }
    try {
      runs = await api.listWorkflowRuns(
          workspaceid: wf.workspaceId, workflowid: wf.id);
    } catch (_) {
      runs = const [];
    }
    notifyListeners();
  }

  /// Run the workflow, streaming live progress. [inputs] override the
  /// workflow's declared input defaults.
  Future<void> run(
    String workspaceId,
    String workflowId, {
    Map<String, String> inputs = const {},
  }) async {
    if (running) return;
    running = true;
    lastRun = null;
    error = null;
    _cancelRequested = false;
    progress.clear();
    notifyListeners();

    final stream = api.runWorkflowStream(
        workspaceid: workspaceId, workflowid: workflowId, inputs: inputs);
    await _runSub?.cancel();
    _runSub = stream.listen(
      handleRunEvent,
      onError: (Object e) {
        error = e.toString();
        running = false;
        notifyListeners();
      },
      onDone: () {
        if (running) {
          // Stream closed without a terminal event (shouldn't happen).
          running = false;
          notifyListeners();
        }
      },
    );
  }

  /// Apply one live progress event. Extracted from the stream listener so
  /// tests can drive it directly.
  void handleRunEvent(WorkflowRunEvent event) {
    switch (event) {
      case WorkflowRunEvent_RunStarted(:final runId):
        progress.runId = runId;
        // A cancel pressed before the run registered applies now.
        if (_cancelRequested) {
          _cancelRequested = false;
          api.cancelWorkflowRun(runid: runId).ignore();
        }
      case WorkflowRunEvent_StepStarted(:final stepId, :final stepName):
        progress.currentStepId = stepId;
        progress.currentStepName = stepName;
      case WorkflowRunEvent_StepFinished(:final result):
        progress.steps.add(result);
        if (progress.currentStepId == result.stepId) {
          progress.currentStepId = null;
          progress.currentStepName = null;
        }
      case WorkflowRunEvent_RunFinished(:final run):
        lastRun = run;
        running = false;
        refreshRuns();
      case WorkflowRunEvent_RunError(:final message):
        error = message;
        running = false;
    }
    notifyListeners();
  }

  /// Cancel the active run. Teardown steps still run; the final record
  /// arrives via the stream. When pressed before the run registers (the
  /// brief window before RunStarted), the cancel is applied as soon as
  /// the run id arrives.
  Future<void> cancelRun() async {
    final runId = progress.runId;
    if (runId == null) {
      if (running) _cancelRequested = true;
      return;
    }
    try {
      await api.cancelWorkflowRun(runid: runId);
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  bool _cancelRequested = false;

  /// Clear the displayed error (dismiss button on the error strip).
  void clearError() {
    error = null;
    notifyListeners();
  }

  /// Load a historical run into the results panel.
  void showRun(WorkflowRun run) {
    lastRun = run;
    notifyListeners();
  }

  void closeEditor() {
    active = null;
    lastRun = null;
    validation = const [];
    runs = const [];
    progress.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _runSub?.cancel();
    super.dispose();
  }
}
