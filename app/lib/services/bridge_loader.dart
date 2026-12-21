import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart';

import '../bridge/frb_generated.dart';

/// Loads `veyak_bridge` shared library from release, debug, bundle, or default paths
/// and initializes the Flutter Rust Bridge runtime.
class BridgeLoader {
  BridgeLoader._();

  static bool _initialized = false;

  static Future<void> ensureInitialized() async {
    if (_initialized) return;

    ExternalLibrary? externalLib;
    if (!kIsWeb) {
      final resolvedPath = _findLibraryPath();
      if (resolvedPath != null) {
        externalLib = ExternalLibrary.open(resolvedPath);
      }
    }

    await RustLib.init(externalLibrary: externalLib);
    _initialized = true;
  }

  static String? _findLibraryPath() {
    final libName = _platformLibraryName();
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final cwd = Directory.current.path;

    final candidates = <String>[
      // Bundled desktop executable sibling / lib directory
      '$exeDir/lib/$libName',
      '$exeDir/$libName',
      '$exeDir/../Frameworks/$libName',
      // Running from `app/`
      '$cwd/../target/release/$libName',
      '$cwd/../target/debug/$libName',
      // Running from repo root
      '$cwd/target/release/$libName',
      '$cwd/target/debug/$libName',
      // Explicit repo dev paths
      '$cwd/build/linux/x64/release/bundle/lib/$libName',
      '$cwd/build/linux/x64/debug/bundle/lib/$libName',
    ];

    for (final path in candidates) {
      if (File(path).existsSync()) {
        return File(path).resolveSymbolicLinksSync();
      }
    }
    return null;
  }

  static String _platformLibraryName() {
    if (Platform.isLinux) return 'libveyak_bridge.so';
    if (Platform.isMacOS) return 'libveyak_bridge.dylib';
    if (Platform.isWindows) return 'veyak_bridge.dll';
    return 'libveyak_bridge.so';
  }
}
