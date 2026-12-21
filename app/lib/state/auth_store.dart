import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../bridge/api.dart' as api;
import '../bridge/models.dart';

class AuthStore extends ChangeNotifier {
  User? user;
  AuthTokens? tokens;
  bool isLoading = false;
  String? error;

  bool get isAuthenticated {
    if (user == null || tokens == null) return false;
    final exp = tokens!.expiresAt.toInt();
    if (exp > 0) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      if (nowSec >= exp) return false;
    }
    return true;
  }

  Future<void> init() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final state = await api.getAuthState();
      final valid = await api.isAuthenticated();
      if (valid) {
        user = state.user;
        tokens = state.tokens;
      } else {
        user = null;
        tokens = null;
      }
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> login() async {
    if (isLoading) return;
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final loopbackUri = await api.oauthStartServer(
        ports: Uint16List.fromList(const [19990, 19991, 19992]),
      );
      final authorizeUrl =
          await api.authStartLogin(loopbackUri: loopbackUri);

      final uri = Uri.parse(authorizeUrl);
      final launched =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        throw StateError('Could not launch browser for sign-in.');
      }

      final callbackUrl = await api
          .oauthWaitRedirectUri()
          .timeout(const Duration(minutes: 3));
      final state = await api.authHandleCallback(callbackUrl: callbackUrl);
      user = state.user;
      tokens = state.tokens;
    } catch (e) {
      error = e.toString();
    } finally {
      try {
        await api.oauthCancelServer();
      } catch (_) {}
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> cancelLogin() async {
    try {
      await api.oauthCancelServer();
    } catch (_) {}
    if (isLoading) {
      isLoading = false;
      error = 'Sign-in cancelled';
      notifyListeners();
    }
  }

  Future<void> handleExternalCallback(String callbackUrl) async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final state = await api.authHandleCallback(callbackUrl: callbackUrl);
      user = state.user;
      tokens = state.tokens;
    } catch (e) {
      error = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    isLoading = true;
    error = null;
    notifyListeners();
    try {
      final logoutUrl = await api.authLogout();
      user = null;
      tokens = null;
      final uri = Uri.tryParse(logoutUrl);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      error = e.toString();
      user = null;
      tokens = null;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }
}
