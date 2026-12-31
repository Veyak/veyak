import 'dart:math' as math;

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
    final steps = List<WorkflowStep>.from(workflow.steps)
      ..add(WorkflowStep(
        id: newId,
        name: requestName(chosen),
        requestId: requestId(chosen),
        extract: const [],
        onStatus: const [],
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
      ));
    await store.save(_copyWorkflow(workflow, steps: steps));
    if (mounted) setState(() => _selectedStepId = newId);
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

  const _GraphLayout({
    required this.nodes,
    required this.edges,
    required this.width,
    required this.height,
    required this.hasSuccess,
    required this.hasFailure,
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

  // Terminal nodes: success is always shown (the flow's end); failure only
  // when a fail rule references it.
  var hasFailure = false;
  for (final s in steps) {
    for (final r in s.onStatus) {
      if (r.action is StepAction_Fail) hasFailure = true;
    }
  }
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

  final width = _pad * 2 + (maxL + 1) * (_nodeW + _hGap) + _nodeW;
  final height = _pad * 2 + contentH;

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
      final label = _statusLabel(r.status);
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
        case StepAction_Retry():
          addEdge(s.id, s.id, label, _EdgeKind.goto, true);
      }
    }
  }

  return _GraphLayout(
    nodes: rects,
    edges: edges,
    width: width,
    height: height,
    hasSuccess: hasSuccess,
    hasFailure: hasFailure,
  );
}

/// Edge label for a status rule: the code plus a reason phrase for common
/// codes, so the graph reads "200 OK" / "401 Unauthorized" at a glance.
String _statusLabel(int status) {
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
    final stepIds = wf.steps.map((s) => s.id).toSet();
    final layout = [
      for (final e in _positions.entries)
        if (stepIds.contains(e.key))
          WorkflowNodePos(stepId: e.key, x: e.value.dx, y: e.value.dy),
    ];
    await store.save(_copyWorkflow(wf, layout: layout));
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
                              child: _StepNode(
                                step: workflow.steps[i],
                                index: i,
                                run: widget.run,
                                selected:
                                    workflow.steps[i].id == widget.selectedId,
                                dragging:
                                    _draggingId == workflow.steps[i].id,
                                request: widget.requestsById[
                                    workflow.steps[i].requestId],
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
                        if (layout.hasFailure)
                          Positioned.fromRect(
                            rect: nodes[_failureId]!.shift(origin),
                            child: const _TerminalNode(
                              icon: CupertinoIcons.xmark_circle_fill,
                              label: 'Failed',
                              isError: true,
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

  const _StepNode({
    required this.step,
    required this.index,
    required this.run,
    required this.selected,
    required this.dragging,
    required this.request,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.studio;
    final stepRun = run?.steps.where((s) => s.stepId == step.id).firstOrNull;
    final statusCode = stepRun?.status;

    var border = selected ? t.primary : t.borderMuted;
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
                if (statusCode != null)
                  Text(
                    '$statusCode',
                    style: TextStyle(
                      color: statusCode < 400 ? t.success : t.error,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                    ),
                  ),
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
                  fontFamily: 'monospace',
                ),
              ),
            ],
            const SizedBox(height: 3),
            Text(
              '${step.extract.length} extract · ${step.onStatus.length} rules',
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
  bool shouldRepaint(_GridPainter oldDelegate) => false;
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
          fontFamily: 'monospace',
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
                final steps = [
                  for (final s in workflow.steps)
                    s.id == step.id
                        ? WorkflowStep(
                            id: s.id,
                            name: name.trim(),
                            requestId: s.requestId,
                            extract: s.extract,
                            onStatus: s.onStatus,
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
                          )
                        : s,
                ];
                await store.save(_copyWorkflow(workflow, steps: steps));
              },
            ),
            StudioIconButton(
              icon: CupertinoIcons.trash,
              tooltip: 'Remove step',
              size: 22,
              color: t.error,
              onTap: () async {
                final steps = List<WorkflowStep>.from(workflow.steps)
                  ..removeWhere((s) => s.id == step.id);
                await store.save(_copyWorkflow(workflow, steps: steps));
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
        _ExtractionEditor(step: step, workflow: workflow),
        const SizedBox(height: 8),
        _StatusRuleEditor(step: step, workflow: workflow),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Extraction + status rule editors
// ---------------------------------------------------------------------------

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
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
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
                  StepExtraction(from: from.trim(), to: to.trim(), secret: false, required_: true),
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
        conditions: const [],
        expect: const [],
        set_: const [],
        continueOnFailure: false,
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
          StepAction_Retry(:final maxAttempts) => 'retry ×$maxAttempts',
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
