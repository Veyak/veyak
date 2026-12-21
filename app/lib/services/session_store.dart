import 'dart:convert';
import 'dart:io';

/// Persists the UI session (open tabs + active tab) so the app reopens
/// exactly as it was closed.
///
/// The file lives in the same OS app-data directory the Rust core uses
/// (Tauri `BaseDirs::data_dir()` + bundle identifier), e.g. on Linux
/// `~/.local/share/com.iamdhakrey.veyak/ui_session.json`.
class SessionStore {
  static const String _bundleId = 'com.iamdhakrey.veyak';
  static const String _fileName = 'ui_session.json';

  File get _file {
    final String base;
    if (Platform.isMacOS) {
      base =
          '${Platform.environment['HOME']}/Library/Application Support';
    } else if (Platform.isWindows) {
      base = Platform.environment['APPDATA'] ??
          '${Platform.environment['USERPROFILE']}\\AppData\\Roaming';
    } else {
      base = Platform.environment['XDG_DATA_HOME'] ??
          '${Platform.environment['HOME']}/.local/share';
    }
    final sep = Platform.isWindows ? '\\' : '/';
    return File('$base$sep$_bundleId$sep$_fileName');
  }

  /// Reads the saved session; null when none exists or it is unreadable.
  Future<({List<String> openTabs, String? activeTab})?> read() async {
    try {
      final file = _file;
      if (!file.existsSync()) return null;
      final map = (jsonDecode(await file.readAsString()) as Map)
          .cast<String, dynamic>();
      final tabs = [
        for (final t in (map['openTabs'] as List?) ?? const [])
          if (t is String && t.isNotEmpty) t,
      ];
      return (openTabs: tabs, activeTab: map['activeTab'] as String?);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(List<String> openTabs, String? activeTab) async {
    try {
      final file = _file;
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({
        'openTabs': openTabs,
        'activeTab': activeTab,
      }));
    } catch (_) {
      // Session persistence is best-effort; never break the UI over it.
    }
  }
}
