import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../bridge/api.dart' as api;
import '../bridge/models.dart';

class SettingsStore extends ChangeNotifier {
  AppSettings? settings;
  List<String> systemFonts = const [];
  bool isLoading = false;
  bool isLoadingFonts = false;
  bool isSettingsOpen = false;
  String? error;

  // Shell layout state
  double sidebarWidth = 264;
  bool isSidebarOpen = true;
  Axis splitAxis = Axis.horizontal;

  void openSettings() {
    isSettingsOpen = true;
    notifyListeners();
    fetchSettings();
    if (systemFonts.isEmpty) {
      loadSystemFonts();
    }
  }

  void closeSettings() {
    if (!isSettingsOpen) return;
    isSettingsOpen = false;
    notifyListeners();
  }

  void toggleSidebar([bool? open]) {
    isSidebarOpen = open ?? !isSidebarOpen;
    notifyListeners();
  }

  void setSidebarWidth(double width) {
    final clamped = width.clamp(180.0, 500.0);
    if (clamped == sidebarWidth) return;
    sidebarWidth = clamped;
    notifyListeners();
  }

  void toggleSplitAxis() {
    splitAxis =
        splitAxis == Axis.horizontal ? Axis.vertical : Axis.horizontal;
    notifyListeners();
  }

  void setSplitAxis(Axis axis) {
    if (splitAxis == axis) return;
    splitAxis = axis;
    notifyListeners();
  }

  Future<void> _loadCustomFontIfNeeded(FontSettings? font) async {
    final path = font?.customFontPath?.trim();
    if (path == null || path.isEmpty) return;
    final file = File(path);
    if (!file.existsSync()) return;
    final family = font!.fontFamily.split(',').first.trim().replaceAll('"', '');
    if (family.isEmpty) return;
    try {
      final bytes = await file.readAsBytes();
      final loader = FontLoader(family);
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    } catch (_) {}
  }

  Future<void> fetchSettings() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      settings = await api.getSettings();
      await _loadCustomFontIfNeeded(settings?.font);
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadSystemFonts() async {
    isLoadingFonts = true;
    notifyListeners();
    try {
      systemFonts = await api.getSystemFonts();
    } catch (e) {
      error = e.toString();
    } finally {
      isLoadingFonts = false;
      notifyListeners();
    }
  }

  Future<void> updateSettings(AppSettings updated, {bool close = true}) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      await _loadCustomFontIfNeeded(updated.font);
      await api.updateSettings(settings: updated);
      settings = updated;
      if (close) {
        isSettingsOpen = false;
      }
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateFontSettings({
    String? appFontFamily,
    String? fontFamily,
    String? customFontPath,
    bool clearCustomFont = false,
    int? fontSize,
    double? lineHeight,
    bool? enableLigatures,
  }) async {
    final cur = settings ?? await AppSettings.default_();
    final curFont = cur.font;
    final nextFont = FontSettings(
      appFontFamily: appFontFamily ?? curFont.appFontFamily,
      fontFamily: fontFamily ?? curFont.fontFamily,
      customFontPath:
          clearCustomFont ? null : (customFontPath ?? curFont.customFontPath),
      fontSize: fontSize ?? curFont.fontSize,
      lineHeight: lineHeight ?? curFont.lineHeight,
      enableLigatures: enableLigatures ?? curFont.enableLigatures,
    );
    final nextSettings = AppSettings(
      followRedirects: cur.followRedirects,
      maxRedirects: cur.maxRedirects,
      verifySslCertificates: cur.verifySslCertificates,
      timeoutMs: cur.timeoutMs,
      userAgent: cur.userAgent,
      proxyUrl: cur.proxyUrl,
      workflowRunRetention: cur.workflowRunRetention,
      font: nextFont,
      mcp: cur.mcp,
    );
    await updateSettings(nextSettings, close: false);
  }
}
