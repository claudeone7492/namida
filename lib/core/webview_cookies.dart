import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Keeps Korapay's hosted-checkout cookies durable across page closes and app
/// restarts. The WebView owns the jar; this only flushes Chromium's write
/// buffer and exposes a scoped reset for a broken checkout session.
class WebViewCookies {
  WebViewCookies._();

  static Future<void> flush() async {
    try {
      await CookieManager.instance().flush();
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      await CookieManager.instance().deleteAllCookies();
      await CookieManager.instance().flush();
    } catch (_) {}
  }
}
