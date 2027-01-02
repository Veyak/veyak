import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import '../bridge/api.dart' as api;
import '../bridge/models.dart';

class WorkspaceStore extends ChangeNotifier {
  List<Workspace> workspaces = const [];
  List<Collection> collections = const [];
  List<CollectionTree> allWorkspaceTrees = const [];
  CollectionTree? activeCollectionTree;

  String? activeWorkspaceId;
  String? activeCollectionId;
  String? activeEnvironmentId;

  List<EnvironmentWithVariables> environments = const [];
  List<Theme> themes = const [];
  Theme? activeTheme;
  String activeThemeId = 'veyak-dark';
  Theme? previewedTheme;
  Theme? previousActiveTheme;

  Theme? pendingTheme;
  String? pendingThemeId;
  bool isInstallThemeModalOpen = false;
  bool isInstallingTheme = false;
  bool isLoadingThemePreview = false;
  String? themeInstallError;

  List<AdditionType> additionTypes = const [];

  bool isLoading = false;
  bool isLoadingCollections = false;
  bool isLoadingTree = false;
  String? error;

  /// Clear the displayed error (toast dismiss).
  void clearError() {
    error = null;
    notifyListeners();
  }

  /// Surface a user-facing message as an error toast.
  void showError(String message) {
    error = message;
    notifyListeners();
  }

  Theme? get effectiveTheme => previewedTheme ?? activeTheme;

  EnvironmentWithVariables? get activeEnvironment {
    if (activeEnvironmentId == null) return null;
    for (final e in environments) {
      if (e.environment.id == activeEnvironmentId) return e;
    }
    return null;
  }

  Map<String, String> get activeEnvMap {
    final env = activeEnvironment;
    if (env == null) return const {};
    final map = <String, String>{};
    for (final v in env.variables) {
      if (v.enabled && v.key.isNotEmpty) {
        map[v.key] = v.value;
      }
    }
    return map;
  }

  Future<void> bootstrap() async {
    isLoading = true;
    notifyListeners();
    try {
      await fetchAdditionTypes();
      await fetchWorkspaces();
      final state = await api.getActiveStateFull();
      activeWorkspaceId = state.activeWorkspaceId ??
          (workspaces.isNotEmpty ? workspaces.first.id : null);
      if (state.activeCollectionId != null) {
        activeCollectionId = state.activeCollectionId;
      }
      if (state.activeThemeId != null && state.activeThemeId!.isNotEmpty) {
        activeThemeId = state.activeThemeId!;
      }
      if (state.activeEnvironmentId != null) {
        activeEnvironmentId = state.activeEnvironmentId;
      }
      await fetchThemes();
      if (activeWorkspaceId != null) {
        await fetchCollections();
      }
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchAdditionTypes() async {
    try {
      additionTypes = await api.getAdditionTypes();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> fetchWorkspaces() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      workspaces = await api.listWorkspaces();
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> createWorkspace(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final created = await api.createWorkspace(name: trimmed);
      workspaces = [...workspaces, created];
      if (activeWorkspaceId == null || workspaces.length == 1) {
        await setActiveWorkspace(created.id);
      }
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> renameWorkspace(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.renameWorkspace(id: id, name: trimmed);
      workspaces = workspaces
          .map((w) => w.id == id
              ? Workspace(
                  id: w.id,
                  name: trimmed,
                  createdAt: w.createdAt,
                  updatedAt: DateTime.now().toIso8601String(),
                )
              : w)
          .toList();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> deleteWorkspace(String id) async {
    try {
      await api.deleteWorkspace(id: id);
      workspaces = workspaces.where((w) => w.id != id).toList();
      if (activeWorkspaceId == id) {
        final next = workspaces.isNotEmpty ? workspaces.first.id : null;
        if (next != null) {
          await setActiveWorkspace(next);
        } else {
          activeWorkspaceId = null;
          collections = const [];
          allWorkspaceTrees = const [];
          activeCollectionId = null;
          activeCollectionTree = null;
          environments = const [];
          activeEnvironmentId = null;
          notifyListeners();
        }
      } else {
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> setActiveWorkspace(String id) async {
    try {
      await api.setActiveWorkspace(id: id);
      activeWorkspaceId = id;
      activeCollectionId = null;
      activeCollectionTree = null;
      allWorkspaceTrees = const [];
      collections = const [];
      environments = const [];
      activeEnvironmentId = null;
      notifyListeners();
      await fetchCollections();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> fetchCollections() async {
    final wsId = activeWorkspaceId;
    if (wsId == null) return;
    isLoadingCollections = true;
    notifyListeners();
    try {
      collections = await api.listCollections(workspaceid: wsId);
      allWorkspaceTrees = await api.getCollectionTrees(workspaceid: wsId);

      var targetColId = activeCollectionId;
      if (targetColId == null || !collections.any((c) => c.id == targetColId)) {
        targetColId = collections.isNotEmpty ? collections.first.id : null;
      }
      activeCollectionId = targetColId;
      isLoadingCollections = false;
      notifyListeners();

      if (targetColId != null) {
        await fetchCollectionTree(targetColId);
        await api.setActiveCollection(collectionid: targetColId);
        await fetchEnvironments(targetColId);
      } else {
        activeCollectionTree = null;
        environments = const [];
        activeEnvironmentId = null;
        await api.setActiveCollection(collectionid: null);
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      isLoadingCollections = false;
      notifyListeners();
    }
  }

  Future<void> fetchCollectionTree(String collectionId) async {
    final wsId = activeWorkspaceId;
    if (wsId == null || collectionId.isEmpty) return;
    isLoadingTree = true;
    notifyListeners();
    try {
      final tree = await api.getCollectionTree(
        workspaceid: wsId,
        collectionid: collectionId,
      );
      if (collectionId == activeCollectionId || activeCollectionTree == null) {
        activeCollectionTree = tree;
      }
      final existingIdx =
          allWorkspaceTrees.indexWhere((t) => t.collection.id == collectionId);
      if (existingIdx >= 0) {
        final copy = [...allWorkspaceTrees];
        copy[existingIdx] = tree;
        allWorkspaceTrees = copy;
      } else {
        allWorkspaceTrees = [...allWorkspaceTrees, tree];
      }
    } catch (e) {
      error = e.toString();
    } finally {
      isLoadingTree = false;
      notifyListeners();
    }
  }

  Future<void> setActiveCollection(String? id) async {
    activeCollectionId = id;
    notifyListeners();
    try {
      await api.setActiveCollection(collectionid: id);
      if (id != null) {
        await fetchCollectionTree(id);
        await fetchEnvironments(id);
      } else {
        activeCollectionTree = null;
        environments = const [];
        activeEnvironmentId = null;
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> createCollection(String name) async {
    final wsId = activeWorkspaceId;
    final trimmed = name.trim();
    if (wsId == null || trimmed.isEmpty) return;
    isLoadingCollections = true;
    notifyListeners();
    try {
      final created =
          await api.createCollection(workspaceid: wsId, name: trimmed);
      collections = [...collections, created];
      activeCollectionId = created.id;
      isLoadingCollections = false;
      notifyListeners();
      await setActiveCollection(created.id);
    } catch (e) {
      error = e.toString();
      isLoadingCollections = false;
      notifyListeners();
    }
  }

  Future<void> renameCollection(String collectionId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.renameCollection(collectionid: collectionId, name: trimmed);
      collections = collections
          .map((c) => c.id == collectionId
              ? Collection(
                  id: c.id,
                  workspaceId: c.workspaceId,
                  name: trimmed,
                  sortOrder: c.sortOrder,
                  activeEnvironmentId: c.activeEnvironmentId,
                )
              : c)
          .toList();
      if (activeCollectionId == collectionId) {
        await fetchCollectionTree(collectionId);
      } else {
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> cloneCollection(String collectionId) async {
    try {
      final cloned = await api.cloneCollection(collectionid: collectionId);
      collections = [...collections, cloned];
      notifyListeners();
      await setActiveCollection(cloned.id);
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> deleteCollection(String collectionId) async {
    try {
      await api.deleteCollection(collectionid: collectionId);
      collections = collections.where((c) => c.id != collectionId).toList();
      allWorkspaceTrees = allWorkspaceTrees
          .where((t) => t.collection.id != collectionId)
          .toList();
      if (activeCollectionId == collectionId) {
        final next = collections.isNotEmpty ? collections.first.id : null;
        await setActiveCollection(next);
      } else {
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> createFolder(
    String collectionId,
    String? parentFolderId,
    String name,
  ) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.createFolder(
        collectionid: collectionId,
        parentfolderid: parentFolderId,
        name: trimmed,
      );
      await fetchCollectionTree(collectionId);
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> renameFolder(
      String collectionId, String folderId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.renameFolder(
          collectionid: collectionId, folderid: folderId, name: trimmed);
      await fetchCollectionTree(collectionId);
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> deleteFolder(String folderId) async {
    try {
      await api.deleteFolder(folderid: folderId);
      if (activeCollectionId != null) {
        await fetchCollectionTree(activeCollectionId!);
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<RequestItem?> createRequest(
    String collectionId,
    String? folderId,
    String name,
    String reqType,
  ) async {
    try {
      final created = await api.createRequest(
        collectionid: collectionId,
        folderid: folderId,
        name: name.trim().isEmpty ? 'Untitled request' : name.trim(),
        reqtype: reqType,
      );
      await fetchCollectionTree(collectionId);
      return created;
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<RequestItem?> createWsRequest(
    String collectionId,
    String? folderId,
    String name,
  ) async {
    try {
      final created = await api.createWsRequest(
        collectionid: collectionId,
        folderid: folderId,
        name: name.trim().isEmpty ? 'WebSocket' : name.trim(),
      );
      await fetchCollectionTree(collectionId);
      return RequestItem.http(created);
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> renameRequest(String requestId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.renameRequest(requestid: requestId, name: trimmed);
      if (activeCollectionId != null) {
        await fetchCollectionTree(activeCollectionId!);
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<RequestItem?> duplicateRequest(String requestId) async {
    try {
      final dup = await api.duplicateRequest(requestid: requestId);
      if (activeCollectionId != null) {
        await fetchCollectionTree(activeCollectionId!);
      }
      return dup;
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteRequest(String requestId) async {
    try {
      await api.deleteRequest(requestid: requestId);
      if (activeCollectionId != null) {
        await fetchCollectionTree(activeCollectionId!);
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> moveItem({
    required String itemId,
    required String itemType,
    required String? targetFolderId,
    required int newSortOrder,
  }) async {
    try {
      await api.moveItem(
        requestid: itemId,
        itemtype: itemType,
        targetFolderId: targetFolderId,
        newSortOrder: PlatformInt64Util.from(newSortOrder),
      );
      if (activeCollectionId != null) {
        await fetchCollectionTree(activeCollectionId!);
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  // -------------------------------------------------------------------------
  // Environments
  // -------------------------------------------------------------------------

  Future<void> fetchEnvironments([String? collectionId]) async {
    final targetColId = collectionId ?? activeCollectionId;
    if (targetColId == null) {
      environments = const [];
      activeEnvironmentId = null;
      notifyListeners();
      return;
    }
    try {
      final envs = await api.listEnvironments(
        workspaceid: activeWorkspaceId,
        collectionid: targetColId,
      );
      ActiveState? fullState;
      try {
        fullState = await api.getActiveStateFull();
      } catch (_) {}

      String? targetEnvId;
      final colMap = fullState?.collectionActiveEnvironments;
      if (colMap != null && colMap.containsKey(targetColId)) {
        final saved = colMap[targetColId];
        if (envs.any((e) => e.environment.id == saved)) {
          targetEnvId = saved;
        }
      }
      if (targetEnvId == null && activeEnvironmentId != null) {
        if (envs.any((e) => e.environment.id == activeEnvironmentId)) {
          targetEnvId = activeEnvironmentId;
        }
      }
      var defaultedFromEmpty = false;
      if (targetEnvId == null && envs.isNotEmpty) {
        targetEnvId = envs.first.environment.id;
        defaultedFromEmpty = true;
      }

      environments = envs;
      activeEnvironmentId = targetEnvId;
      notifyListeners();
      if (defaultedFromEmpty && targetEnvId != null) {
        try {
          await api.setActiveEnvironment(
            collectionid: targetColId,
            environmentid: targetEnvId,
          );
        } catch (_) {}
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<String?> createEnvironment(String collectionId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    try {
      final created = await api.createEnvironment(
        workspaceid: activeWorkspaceId,
        collectionid: collectionId,
        name: trimmed,
      );
      await fetchEnvironments(collectionId);
      await setActiveEnvironment(created.id);
      return created.id;
    } catch (e) {
      error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> renameEnvironment(String environmentId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    try {
      await api.renameEnvironment(environmentid: environmentId, name: trimmed);
      environments = environments
          .map((ev) => ev.environment.id == environmentId
              ? EnvironmentWithVariables(
                  environment: Environment(
                    id: ev.environment.id,
                    collectionId: ev.environment.collectionId,
                    name: trimmed,
                    sortOrder: ev.environment.sortOrder,
                  ),
                  variables: ev.variables,
                )
              : ev)
          .toList();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> deleteEnvironment(String environmentId) async {
    try {
      await api.deleteEnvironment(environmentid: environmentId);
      environments = environments
          .where((e) => e.environment.id != environmentId)
          .toList();
      if (activeEnvironmentId == environmentId) {
        final next =
            environments.isNotEmpty ? environments.first.environment.id : null;
        await setActiveEnvironment(next);
      } else {
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> saveVariables(
    String environmentId,
    List<EnvironmentVariable> variables,
  ) async {
    try {
      await api.replaceVariables(
          environmentid: environmentId, variables: variables);
      environments = environments
          .map((e) => e.environment.id == environmentId
              ? EnvironmentWithVariables(
                  environment: e.environment,
                  variables: variables,
                )
              : e)
          .toList();
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> setActiveEnvironment(String? id) async {
    activeEnvironmentId = id;
    notifyListeners();
    try {
      await api.setActiveEnvironment(
        collectionid: activeCollectionId,
        environmentid: id,
      );
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  // -------------------------------------------------------------------------
  // Themes & Deep Links
  // -------------------------------------------------------------------------

  Future<void> fetchThemes() async {
    try {
      themes = await api.listThemes();
      Theme? target;
      for (final t in themes) {
        if (t.id == activeThemeId) {
          target = t;
          break;
        }
      }
      target ??= themes.isNotEmpty ? themes.first : null;
      if (target != null) {
        activeThemeId = target.id;
        activeTheme = target;
      }
      notifyListeners();
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  void previewTheme(Theme theme) {
    // Idempotent: hover-driven previews re-fire on every rebuild; only
    // notify when the previewed theme actually changes.
    if (previewedTheme?.id == theme.id) return;
    previousActiveTheme ??= activeTheme;
    previewedTheme = theme;
    notifyListeners();
  }

  void revertThemePreview() {
    previewedTheme = null;
    previousActiveTheme = null;
    pendingTheme = null;
    pendingThemeId = null;
    notifyListeners();
  }

  Future<void> setActiveThemeId(String id) async {
    Theme? target;
    for (final t in themes) {
      if (t.id == id) {
        target = t;
        break;
      }
    }
    if (target == null) return;
    activeTheme = target;
    activeThemeId = target.id;
    previewedTheme = null;
    previousActiveTheme = null;
    notifyListeners();
    try {
      await api.setActiveTheme(id: id);
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> deleteCustomTheme(String themeId) async {
    try {
      await api.deleteTheme(id: themeId);
      themes = themes.where((t) => t.id != themeId).toList();
      if (activeThemeId == themeId && themes.isNotEmpty) {
        await setActiveThemeId(themes.first.id);
      } else {
        notifyListeners();
      }
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> handleDeepLink(String rawUrl) async {
    try {
      final parsed = await api.parseThemeLink(rawUrl: rawUrl);
      if (parsed == null) return;
      await openInstallThemeModal(parsed.theme ?? parsed.id);
    } catch (e) {
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> openInstallThemeModal(Object themeOrId) async {
    if (themes.isEmpty) {
      await fetchThemes();
    }
    previousActiveTheme = activeTheme;

    if (themeOrId is Theme) {
      pendingTheme = themeOrId;
      pendingThemeId = themeOrId.id;
      isInstallThemeModalOpen = true;
      isLoadingThemePreview = false;
      themeInstallError = null;
      previewedTheme = themeOrId;
      notifyListeners();
      return;
    }

    final id = themeOrId.toString();
    pendingTheme = null;
    pendingThemeId = id;
    isInstallThemeModalOpen = true;
    isLoadingThemePreview = true;
    themeInstallError = null;
    notifyListeners();

    try {
      final preview = await api.fetchThemePreview(id: id);
      pendingTheme = preview;
      isLoadingThemePreview = false;
      previewedTheme = preview;
    } catch (e) {
      isLoadingThemePreview = false;
      themeInstallError = e.toString();
    }
    notifyListeners();
  }

  void closeInstallThemeModal({bool revert = true}) {
    isInstallThemeModalOpen = false;
    isInstallingTheme = false;
    isLoadingThemePreview = false;
    themeInstallError = null;
    if (revert) {
      revertThemePreview();
    } else {
      notifyListeners();
    }
  }

  Future<void> confirmInstallTheme() async {
    final target = pendingTheme ?? previewedTheme;
    final idToInstall = target?.id ?? pendingThemeId;
    if (idToInstall == null) return;

    isInstallingTheme = true;
    themeInstallError = null;
    notifyListeners();

    try {
      final installed = target != null
          ? await api.saveTheme(theme: target)
          : await api.installTheme(id: idToInstall);
      await fetchThemes();
      await setActiveThemeId(installed.id);
      isInstallThemeModalOpen = false;
      pendingTheme = null;
      pendingThemeId = null;
      previewedTheme = null;
      previousActiveTheme = null;
    } catch (e) {
      themeInstallError = e.toString();
    } finally {
      isInstallingTheme = false;
      notifyListeners();
    }
  }

  // -------------------------------------------------------------------------
  // Import / Export
  // -------------------------------------------------------------------------

  Future<ImportFormat> detectFormat(String content) =>
      api.detectImportFormat(content: content);

  Future<ImportSummary> importDataContent(
    String content, {
    ImportFormat? format,
    String? targetCollectionId,
  }) async {
    final wsId = activeWorkspaceId;
    if (wsId == null) throw StateError('No active workspace selected');
    final summary = await api.importData(
      workspaceid: wsId,
      targetCollectionId: targetCollectionId,
      content: content,
      format: format,
    );
    await fetchCollections();
    final targetCol = targetCollectionId ?? activeCollectionId;
    if (targetCol != null) {
      await fetchEnvironments(targetCol);
    }
    return summary;
  }

  Future<ImportSummary> importFileContent(
    String filePath, {
    ImportFormat? format,
    String? targetCollectionId,
  }) async {
    final wsId = activeWorkspaceId;
    if (wsId == null) throw StateError('No active workspace selected');
    final summary = await api.importFile(
      workspaceid: wsId,
      targetCollectionId: targetCollectionId,
      filePath: filePath,
      format: format,
    );
    await fetchCollections();
    final targetCol = targetCollectionId ?? activeCollectionId;
    if (targetCol != null) {
      await fetchEnvironments(targetCol);
    }
    return summary;
  }

  Future<String> exportCollectionContent(
    String collectionId,
    ExportFormat format,
  ) {
    final wsId = activeWorkspaceId;
    if (wsId == null) throw StateError('No active workspace selected');
    return api.exportCollection(
      workspaceid: wsId,
      collectionid: collectionId,
      format: format,
    );
  }

  Future<String> exportWorkspaceContent(ExportFormat format) {
    final wsId = activeWorkspaceId;
    if (wsId == null) throw StateError('No active workspace selected');
    return api.exportWorkspace(workspaceid: wsId, format: format);
  }

  Future<String> exportEnvironmentContent(
    String environmentId,
    ExportFormat format,
  ) {
    final wsId = activeWorkspaceId;
    if (wsId == null) throw StateError('No active workspace selected');
    return api.exportEnvironment(
      workspaceid: wsId,
      environmentid: environmentId,
      format: format,
    );
  }
}
