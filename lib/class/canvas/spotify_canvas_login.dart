import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Signs in to Spotify in a WebView and reads the web player's access token,
/// which is what the Canvas endpoint accepts.
Future<String?> showSpotifyCanvasLogin(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<String>(
    MaterialPageRoute(builder: (_) => const SpotifyCanvasLoginPage()),
  );
}

class SpotifyCanvasLoginPage extends StatefulWidget {
  const SpotifyCanvasLoginPage({super.key});

  @override
  State<SpotifyCanvasLoginPage> createState() => _SpotifyCanvasLoginPageState();
}

class _SpotifyCanvasLoginPageState extends State<SpotifyCanvasLoginPage> {
  static final _loginUrl = WebUri('https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F');
  static final _tokenUrl = WebUri('https://open.spotify.com/get_access_token?reason=transport&productType=web_player');

  InAppWebViewController? _controller;
  bool _reading = false;
  String? _error;

  Future<void> _readToken() async {
    final controller = _controller;
    if (controller == null || _reading) return;
    _reading = true;
    try {
      final raw = await controller.evaluateJavascript(source: 'document.body ? document.body.innerText : ""');
      final text = raw?.toString() ?? '';
      final start = text.indexOf('{');
      final end = text.lastIndexOf('}');
      if (start < 0 || end <= start) {
        if (mounted) setState(() => _error = 'Sign in first, then tap the check mark.');
        return;
      }
      final decoded = jsonDecode(text.substring(start, end + 1));
      final token = decoded is Map ? (decoded['accessToken'] ?? decoded['access_token'])?.toString() : null;
      if (token == null || token.isEmpty) {
        if (mounted) setState(() => _error = 'Spotify returned no access token.');
        return;
      }
      if (mounted) Navigator.of(context).pop(token);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not read the token: $error');
    } finally {
      _reading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sign in to Spotify'),
        actions: [
          IconButton(
            tooltip: 'Connect Canvas',
            icon: const Icon(Icons.check),
            onPressed: () async {
              await _controller?.loadUrl(urlRequest: URLRequest(url: _tokenUrl));
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          Expanded(
            child: InAppWebView(
              initialUrlRequest: URLRequest(url: _loginUrl),
              initialSettings: InAppWebViewSettings(
                thirdPartyCookiesEnabled: true,
                sharedCookiesEnabled: true,
                useHybridComposition: true,
                userAgent: 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
              ),
              onWebViewCreated: (controller) => _controller = controller,
              onLoadStop: (controller, url) async {
                if (url?.host == 'open.spotify.com' && (url?.path.contains('get_access_token') ?? false)) {
                  await Future<void>.delayed(const Duration(milliseconds: 300));
                  await _readToken();
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
