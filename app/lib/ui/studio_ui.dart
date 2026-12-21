/// Veyak Studio UI kit (fresh design).
///
/// Barrel that replaces `package:flutter/material.dart` across the app:
///  - `package:flutter/widgets.dart` (framework primitives)
///  - `package:cupertino_ui/cupertino_ui.dart` (app shell / theme plumbing)
///  - `studio_controls.dart` (custom components styled by Studio tokens)
library;

export 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoApp, CupertinoThemeData, CupertinoTextThemeData;
export 'package:flutter/widgets.dart';

export '../theme/studio_theme.dart';
export 'studio_controls.dart';
