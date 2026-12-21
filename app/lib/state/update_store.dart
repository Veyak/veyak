import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

/// Result of a release metadata check, mirroring the Tauri updater payload
/// served from `latest.json` on GitHub releases.
class UpdateInfo {
  final String version;
  final String notes;
  final String pubDate;
  final String? assetUrl;

  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.pubDate,
    this.assetUrl,
  });
}

/// Flutter port of the Tauri auto-updater state (see `src/hooks/useAutoUpdater.ts`).
///
/// Checks `https://github.com/Veyak/veyak/releases/latest/download/latest.json`,
/// compares semantic versions and (on demand) downloads the matching platform
/// asset with progress reporting. Self-installation is not possible in the
/// Flutter desktop runtime, so the downloaded file is surfaced to the user for
/// manual replacement — the GUI states of the original remain identical.
class UpdateStore extends ChangeNotifier {
  static const String endpoint =
      'https://github.com/iamdhakrey/veyak/releases/latest/download/latest.json';
  static const String releasesPage =
      'https://github.com/iamdhakrey/veyak/releases/latest';

  /// Keep in sync with `app/pubspec.yaml` (version: 0.8.1+1).
  static const String currentVersion = '0.8.1';

  UpdateStore() {
    // Mirror the original behaviour: check shortly after app start.
    _startupTimer = Timer(const Duration(seconds: 2), checkForUpdate);
  }

  Timer? _startupTimer;
  bool _disposed = false;

  bool updateAvailable = false;
  bool isUpdating = false;
  bool isDownloading = false;
  bool downloaded = false;
  double progress = 0.0;
  String? error;
  String releaseVersion = '';
  String changelog = '';
  String releasedAt = '';
  String? downloadedPath;

  UpdateInfo? _pending;

  /// Non-silent error surfaced in the overlay (only after explicit retry /
  /// failed download). Startup check failures stay silent by design.
  String? get visibleError => error;

  bool get showOverlay =>
      updateAvailable || isUpdating || downloaded || visibleError != null;

  @override
  void dispose() {
    _disposed = true;
    _startupTimer?.cancel();
    super.dispose();
  }

  List<int> _parseVersion(String v) {
    final clean = v.startsWith('v') ? v.substring(1) : v;
    return clean
        .split('.')
        .map((part) => int.tryParse(part.replaceAll(RegExp(r'[^0-9].*$'), '')) ?? 0)
        .toList();
  }

  bool isNewerThanCurrent(String candidate) {
    final a = _parseVersion(currentVersion);
    final b = _parseVersion(candidate);
    final len = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < len; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      if (bv > av) return true;
      if (bv < av) return false;
    }
    return false;
  }

  String _platformKey() {
    final arch = _isArm64() ? 'aarch64' : 'x86_64';
    if (Platform.isMacOS) return 'darwin-$arch';
    if (Platform.isWindows) return 'windows-x86_64';
    if (Platform.isLinux) return 'linux-$arch';
    return 'linux-x86_64';
  }

  bool _isArm64() {
    final machine = (Platform.environment['PROCESSOR_ARCHITECTURE'] ??
            Platform.version)
        .toLowerCase();
    return machine.contains('arm64') || machine.contains('aarch64');
  }

  Future<UpdateInfo?> _fetchUpdateInfo() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(endpoint));
      request.headers.set(HttpHeaders.userAgentHeader, 'veyak/$currentVersion');
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) return null;
      final data = jsonDecode(body) as Map<String, dynamic>;
      final platforms = data['platforms'];
      String? assetUrl;
      if (platforms is Map<String, dynamic>) {
        final entry = platforms[_platformKey()];
        if (entry is Map<String, dynamic>) {
          assetUrl = entry['url'] as String?;
        }
      }
      return UpdateInfo(
        version: (data['version'] as String? ?? '').trim(),
        notes: (data['notes'] as String? ?? '').trim(),
        pubDate: (data['pub_date'] as String? ?? '').trim(),
        assetUrl: assetUrl,
      );
    } finally {
      client.close();
    }
  }

  Future<void> checkForUpdate({bool silent = true}) async {
    if (!silent) error = null;
    try {
      final info = await _fetchUpdateInfo();
      if (_disposed) return;
      if (info != null &&
          info.version.isNotEmpty &&
          isNewerThanCurrent(info.version)) {
        _pending = info;
        releaseVersion = info.version;
        changelog = info.notes;
        releasedAt = info.pubDate;
        updateAvailable = true;
        isUpdating = false;
        downloaded = false;
        progress = 0.0;
      } else {
        updateAvailable = false;
      }
    } catch (_) {
      if (!silent) {
        error = 'Failed to check for updates. The remote endpoint is '
            'unreachable. Check your internet connection or proxy settings.';
      }
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> retry() async {
    error = null;
    notifyListeners();
    await checkForUpdate(silent: false);
  }

  void dismiss() {
    // Intentionally preserves changelog/version for inspection; matches the
    // original "Remind Me Later" which simply hides the overlay.
    updateAvailable = false;
    isUpdating = false;
    progress = 0.0;
    error = null;
    downloaded = false;
    notifyListeners();
  }

  /// Downloads the platform asset with progress, saving it into the user's
  /// Downloads directory. Unlike the Tauri updater (which installs in place),
  /// the Flutter runtime cannot self-install, so the file is surfaced to
  /// the user for manual replacement.
  Future<void> startUpdate() async {
    if (isUpdating) return;
    isUpdating = true;
    isDownloading = false;
    downloaded = false;
    progress = 0.0;
    error = null;
    downloadedPath = null;
    notifyListeners();

    try {
      var info = _pending;
      final needsManifest =
          info == null || info.assetUrl == null || info.assetUrl!.isEmpty;
      if (needsManifest) {
        info = await _fetchUpdateInfo();
        _pending = info;
      }
      final url = info?.assetUrl;
      if (info == null || url == null) {
        throw StateError('No download artifact published for this platform.');
      }

      isDownloading = true;
      notifyListeners();

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client.getUrl(Uri.parse(url));
        request.headers.set(HttpHeaders.userAgentHeader, 'veyak/$currentVersion');
        request.followRedirects = true;
        request.maxRedirects = 5;
        final response = await request.close();
        if (response.statusCode != 200) {
          throw StateError('Download failed (HTTP ${response.statusCode}).');
        }
        final total = response.contentLength;
        final fileName = url.split('/').last.split('?').first;
        final home = Platform.environment['HOME'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.systemTemp.path;
        final downloads = Directory('$home/Downloads');
        final dir = downloads.existsSync() ? downloads : Directory(home);
        final file = File('${dir.path}/veyak-${info.version}-$fileName');
        final sink = file.openWrite();
        var received = 0;
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          if (total > 0) {
            progress = (received / total) * 100;
            notifyListeners();
          }
        }
        await sink.flush();
        await sink.close();
        downloadedPath = file.path;
        downloaded = true;
        progress = 100.0;
        isUpdating = false;
        isDownloading = false;
        // Best-effort: reveal the artifact so the user can install it.
        unawaited(
          launchUrl(
            Uri.directory(dir.path),
            mode: LaunchMode.externalApplication,
          ).catchError((_) => false),
        );
      } finally {
        client.close();
      }
    } catch (e) {
      if (_disposed) return;
      error = e is StateError
          ? e.message
          : 'Download failed or was interrupted. Please try again.';
      isUpdating = false;
      isDownloading = false;
      progress = 0.0;
    }
    notifyListeners();
  }
}
