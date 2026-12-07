import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:namico_login_manager/namico_login_manager.dart';

/// Google login inside an in-app WebView; returns the merged cookie header.
void installYoutubeLoginRunner() {
  NamicoLoginManager.loginRunner = (config, {required forceSignIn}) {
    final completer = Completer<String?>();
    config.pushPage(_YoutubeLoginPage(completer: completer, forceSignIn: forceSignIn), true);
    return completer.future;
  };
}

class _YoutubeLoginPage extends StatefulWidget {
  const _YoutubeLoginPage({required this.completer, required this.forceSignIn});

  final Completer<String?> completer;
  final bool forceSignIn;

  @override
  State<_YoutubeLoginPage> createState() => _YoutubeLoginPageState();
}

class _YoutubeLoginPageState extends State<_YoutubeLoginPage> {
  bool _finished = false;

  static final _loginUrl = WebUri(
    'https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2F',
  );

  @override
  void dispose() {
    if (!_finished && !widget.completer.isCompleted) widget.completer.complete(null);
    super.dispose();
  }

  Future<void> _finishWithCookies() async {
    if (_finished) return;
    final manager = CookieManager.instance();
    final cookies = <String, String>{};
    for (final url in ['https://www.youtube.com', 'https://www.google.com', 'https://accounts.google.com']) {
      try {
        for (final cookie in await manager.getCookies(url: WebUri(url))) {
          cookies[cookie.name] = cookie.value;
        }
      } catch (_) {}
    }
    final header = cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');
    _finished = true;
    if (!widget.completer.isCompleted) widget.completer.complete(header.isEmpty ? null : header);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign in to YouTube'),
        actions: [
          IconButton(
            icon: const Icon(Icons.check),
            tooltip: 'Finish',
            onPressed: _finishWithCookies,
          ),
        ],
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: _loginUrl),
        initialSettings: InAppWebViewSettings(
          thirdPartyCookiesEnabled: true,
          sharedCookiesEnabled: true,
          useHybridComposition: true,
          mediaPlaybackRequiresUserGesture: false,
          userAgent: 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
        ),
        onLoadStop: (controller, url) async {
          if (_finished) return;
          final host = url?.host ?? '';
          final path = url?.path ?? '';
          if (host.endsWith('youtube.com') && (path == '/' || path.isEmpty)) {
            await Future<void>.delayed(const Duration(milliseconds: 600));
            await _finishWithCookies();
          }
        },
      ),
    );
  }
}
