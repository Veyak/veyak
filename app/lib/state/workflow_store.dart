import 'package:flutter/foundation.dart';

import '../bridge/api.dart' as api;
import '../bridge/models.dart';

/// Which list the sidebar shows: the request tree or the workspace's
/// workflows.
enum SidebarMode { requests, workflows }

/// State for the Workflows feature: the workspace's workflow list, the
/// workflow open in the editor, and the latest run.
class WorkflowStore extends ChangeNotifier {
  List<Workflow> workflows = const [];
  Workflow? active;
  WorkflowRun? lastRun;
  bool running = false;
  String? error;
  SidebarMode sidebarMode = SidebarMode.requests;
  String? _loadedWorkspaceId;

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
    try {
      active = await api.getWorkflow(
          workspaceid: workspaceId, workflowid: workflowId);
      error = null;
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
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

  Future<void> run(String workspaceId, String workflowId) async {
    running = true;
    lastRun = null;
    error = null;
    notifyListeners();
    try {
      lastRun = await api.runWorkflow(
          workspaceid: workspaceId, workflowid: workflowId, inputs: const {});
    } catch (e) {
      error = e.toString();
    } finally {
      running = false;
      notifyListeners();
    }
  }

  void closeEditor() {
    active = null;
    lastRun = null;
    notifyListeners();
  }
}
