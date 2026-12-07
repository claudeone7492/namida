import 'dart:async';

import 'package:flutter/widgets.dart';

enum SignInDecision { forceSignIn }

final class LoginPageConfiguration {
  const LoginPageConfiguration({
    required this.header,
    required this.popPage,
    required this.pushPage,
  });

  final Widget header;
  final void Function(BuildContext context) popPage;
  final void Function(Widget page, bool opaque) pushPage;
}

/// Returns the `Cookie:` header for a finished Google login, or null when the
/// user backed out.
typedef LoginPageRunner = Future<String?> Function(LoginPageConfiguration config, {required bool forceSignIn});

abstract final class NamicoLoginManager {
  static set windowsBrowserArguments(String? arguments) {}

  /// Installed by the app, which owns the WebView implementation.
  static LoginPageRunner? loginRunner;

  static Future<String?> launchLogin(LoginPageConfiguration config, {bool forceSignIn = false}) async {
    final runner = loginRunner;
    if (runner == null) return null;
    return runner(config, forceSignIn: forceSignIn);
  }
}
