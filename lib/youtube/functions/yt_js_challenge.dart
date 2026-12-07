import 'dart:async';
import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:youtipie/youtipie.dart' show BaseEJSSolver, EJSBuilder, LocalSigChallengeSolver, configureJsChallengeSolver;

/// A headless WebView used as a JavaScript runtime for YouTube's own scripts.
///
/// The page is created with a `youtube.com` base URL and no navigation, so
/// scripts can be injected and same-origin `fetch` calls to youtube.com work.
class YoutubeJsRuntime {
  YoutubeJsRuntime._();

  static final instance = YoutubeJsRuntime._();

  static const _initTimeout = Duration(seconds: 60);
  static const _evalTimeout = Duration(seconds: 60);
  static const _html = '<!doctype html><html><head><meta charset="utf-8"></head><body></body></html>';

  HeadlessInAppWebView? _webView;
  InAppWebViewController? _controller;
  Future<InAppWebViewController>? _init;
  Future<void> _queue = Future.value();

  Future<InAppWebViewController> _ensureController() {
    final existing = _controller;
    if (existing != null) return Future.value(existing);
    return _init ??= _createController();
  }

  Future<InAppWebViewController> _createController() async {
    final created = Completer<InAppWebViewController>();
    final webView = HeadlessInAppWebView(
      initialData: InAppWebViewInitialData(data: _html, baseUrl: WebUri('https://www.youtube.com/')),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        allowFileAccessFromFileURLs: true,
        allowUniversalAccessFromFileURLs: true,
        mediaPlaybackRequiresUserGesture: false,
      ),
      onWebViewCreated: (controller) {
        if (!created.isCompleted) created.complete(controller);
      },
    );
    _webView = webView;
    await webView.run();
    final controller = await created.future.timeout(_initTimeout);
    _controller = controller;
    return controller;
  }

  /// Evaluates [source] and returns the raw result as a string. Calls are
  /// serialised because a single WebView is shared by every consumer.
  Future<String?> eval(String source) {
    final result = Completer<String?>();
    _queue = _queue.then((_) async {
      try {
        final controller = await _ensureController();
        final value = await controller.evaluateJavascript(source: source).timeout(_evalTimeout);
        result.complete(value is String ? value : jsonEncode(value));
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    });
    return result.future;
  }

  void dispose() {
    _controller = null;
    _init = null;
    _webView?.dispose();
    _webView = null;
  }
}

/// Solves YouTube's signature and `n` challenges by running the EJS bundle in
/// [YoutubeJsRuntime]. The bundle is injected inline, so the WebView itself
/// never needs network access.
class WebViewEJSSolver extends BaseEJSSolver {
  final _runtime = YoutubeJsRuntime.instance;
  bool _bootstrapped = false;

  @override
  Future<String> executeJavaScript(String jsCode) async {
    if (!_bootstrapped) {
      await _runtime.eval(await EJSBuilder.getJSModules());
      _bootstrapped = true;
    }
    final result = await _runtime.eval(jsCode);
    if (result == null) throw StateError('EJS produced no result');
    return result;
  }

  @override
  void dispose() {
    _bootstrapped = false;
    super.dispose();
  }
}

bool _installed = false;

/// Points youtipie at the WebView-backed solver. Safe to call more than once.
void installYoutubeJsChallengeSolver() {
  if (_installed) return;
  _installed = true;
  configureJsChallengeSolver(LocalSigChallengeSolver(delegate: WebViewEJSSolver()));
}
