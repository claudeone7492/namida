import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'package:namida/controller/kora_verification.dart';
import 'package:namida/controller/navigator_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/constants.dart';
import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/core/webview_cookies.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

enum _KoraCheckoutStatus { loading, verifying, ready, success, failed, pending }

/// Kora (Korapay) hosted checkout, used by the "buy me a coffee" entry points.
///
/// The checkout is the official Checkout Standard iframe, initialised with the
/// publishable key from [Branding.koraActivePublicKey]. After the checkout
/// reports success, [KoraVerification] confirms the charge with the merchant
/// secret instead of relying on a webhook.
class KoraCheckoutPage extends StatefulWidget {
  final int amount;

  const KoraCheckoutPage({super.key, required this.amount});

  @override
  State<KoraCheckoutPage> createState() => _KoraCheckoutPageState();
}

class _KoraCheckoutPageState extends State<KoraCheckoutPage> {
  HttpServer? _server;
  InAppWebViewController? _controller;
  _KoraCheckoutStatus _status = _KoraCheckoutStatus.loading;
  String? _error;
  bool _handled = false;
  bool _verifying = false;

  String _reference = '';

  @override
  void initState() {
    super.initState();
    _startServer();
  }

  @override
  void dispose() {
    unawaited(WebViewCookies.flush());
    _server?.close(force: true);
    super.dispose();
  }

  Future<void> _startServer() async {
    try {
      _reference = '${Branding.appId}_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(1 << 20)}';
      final html = _buildHtml();
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) {
        final response = request.response;
        if (request.uri.path == '/' || request.uri.path.isEmpty) {
          response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.html
            ..write(html)
            ..close();
        } else {
          response
            ..statusCode = HttpStatus.notFound
            ..close();
        }
      });
      if (!mounted) {
        await server.close(force: true);
        return;
      }
      setState(() {
        _server = server;
        _status = _KoraCheckoutStatus.ready;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = _KoraCheckoutStatus.failed;
        _error = '$e';
      });
    }
  }

  String _buildHtml() {
    final amount = widget.amount;
    final currency = Branding.koraCurrency;
    final key = jsonEncode(Branding.koraActivePublicKey);
    final reference = jsonEncode(_reference);
    final customerName = jsonEncode(Branding.koraCustomerName);
    final customerEmail = jsonEncode(Branding.koraCustomerEmail);
    final narration = jsonEncode(Branding.koraSupportNarration);
    final scriptUrl = jsonEncode(Branding.koraCheckoutScriptUrl);
    final appName = jsonEncode(Branding.appName);

    return '''
<!doctype html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
  <style>
    :root { color-scheme: light dark; }
    html, body { margin: 0; padding: 0; height: 100%; background: transparent; }
    body {
      display: flex;
      align-items: center;
      justify-content: center;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
    }
    #panel { max-width: 360px; padding: 24px; text-align: center; }
    #message { margin: 0 0 18px; font-size: 15px; line-height: 1.45; opacity: .8; }
    #pay {
      border: 0;
      border-radius: 999px;
      padding: 14px 30px;
      font-size: 16px;
      font-weight: 700;
      background: #111;
      color: #fff;
      cursor: pointer;
    }
    @media (prefers-color-scheme: dark) {
      #pay { background: #fff; color: #111; }
    }
  </style>
</head>
<body>
  <div id="panel">
    <p id="message">${Branding.koraOpening}</p>
    <button id="pay" onclick="payWithKora()">${Branding.koraPayButton} $currency $amount</button>
  </div>
  <script src=$scriptUrl></script>
  <script>
    var payment = {
      key: $key,
      reference: $reference,
      amount: $amount,
      currency: ${jsonEncode(currency)},
      customer: {
        name: $customerName,
        email: $customerEmail
      },
      narration: $narration,
      metadata: { app: $appName },
      onSuccess: function (data) { notify('koraSuccess', data); },
      onFailed: function (data) { notify('koraFailed', data); },
      onClose: function () { notify('koraClosed', {}); },
      onPending: function () { notify('koraPending', {}); }
    };

    function notify(name, data) {
      try {
        if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
          window.flutter_inappwebview.callHandler(name, data || {});
        }
      } catch (e) {}
    }

    function payWithKora() {
      var message = document.getElementById('message');
      if (typeof Korapay === 'undefined') {
        message.textContent = ${jsonEncode(Branding.koraLoadFailed)};
        return;
      }
      message.textContent = ${jsonEncode(Branding.koraCompleteInWindow)};
      Korapay.initialize(payment);
    }

    window.addEventListener('load', function () {
      setTimeout(payWithKora, 350);
    });
  </script>
</body>
</html>
''';
  }

  void _onCheckoutSuccess() {
    if (_handled || _verifying) return;
    _verifying = true;
    if (mounted) {
      setState(() {
        _status = _KoraCheckoutStatus.verifying;
        _error = null;
      });
    }
    unawaited(_verifyPayment());
  }

  Future<void> _verifyPayment() async {
    final result = await KoraVerification.verify(
      _reference,
      expectedAmount: widget.amount,
      currency: Branding.koraCurrency,
    );
    _verifying = false;
    if (!mounted) return;
    switch (result.status) {
      case KoraVerificationStatus.success:
        _onSuccess();
        return;
      case KoraVerificationStatus.pending:
        _onPending(result.message);
        return;
      case KoraVerificationStatus.failed:
        _onFailed(result.message);
        return;
    }
  }

  void _onSuccess() {
    if (_handled) return;
    _handled = true;
    unawaited(WebViewCookies.flush());
    if (!mounted) return;
    setState(() => _status = _KoraCheckoutStatus.success);
  }

  void _onFailed(dynamic data) {
    if (_handled) return;
    _handled = true;
    unawaited(WebViewCookies.flush());
    if (!mounted) return;
    final message = data is Map ? (data['message'] ?? data['error'] ?? data['status']) : data;
    setState(() {
      _status = _KoraCheckoutStatus.failed;
      _error = message?.toString();
    });
  }

  void _onPending([String? message]) {
    if (_handled) return;
    _handled = true;
    if (!mounted) return;
    setState(() {
      _status = _KoraCheckoutStatus.pending;
      _error = message;
    });
  }

  void _retry() {
    _handled = false;
    _verifying = false;
    _controller = null;
    setState(() {
      _status = _KoraCheckoutStatus.loading;
      _error = null;
    });
    _server?.close(force: true);
    _server = null;
    _startServer();
  }

  @override
  Widget build(BuildContext context) {
    return NamidaPopScope(
      onWillPop: () async {
        NamidaNavigator.inst.popRoot();
        return false;
      },
      child: BackgroundWrapper(
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 4.0),
                  IconButton(
                    onPressed: NamidaNavigator.inst.popRoot,
                    icon: const Icon(Broken.arrow_left_2, size: 24.0),
                  ),
                  const SizedBox(width: 4.0),
                  Expanded(
                    child: NamidaText(
                      Branding.koraSupportTitle,
                      style: NText.medium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 16.0),
                    child: NamidaText(
                      '${Branding.koraCurrency} ${widget.amount}',
                      style: NText.small,
                    ),
                  ),
                ],
              ),
              Expanded(child: _buildBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_status) {
      case _KoraCheckoutStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case _KoraCheckoutStatus.verifying:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 14.0),
              NamidaText(Branding.koraVerifying, style: NText.medium),
            ],
          ),
        );
      case _KoraCheckoutStatus.success:
        return _StatusView(
          icon: Broken.tick_circle,
          title: Branding.koraThankYouTitle,
          message: Branding.koraThankYouMessage,
          actionText: Branding.koraClose,
          onAction: NamidaNavigator.inst.popRoot,
        );
      case _KoraCheckoutStatus.pending:
        return _StatusView(
          icon: Broken.clock,
          title: Branding.koraPendingTitle,
          message: _error?.isNotEmpty == true ? _error! : Branding.koraPendingMessage,
          actionText: Branding.koraClose,
          onAction: NamidaNavigator.inst.popRoot,
        );
      case _KoraCheckoutStatus.failed:
        return _StatusView(
          icon: Broken.warning_2,
          title: Branding.koraUnavailableTitle,
          message: _error?.isNotEmpty == true ? _error! : Branding.koraUnavailableMessage,
          actionText: Branding.koraTryAgain,
          onAction: _retry,
        );
      case _KoraCheckoutStatus.ready:
        final server = _server;
        if (server == null) return const Center(child: CircularProgressIndicator());
        final url = 'http://${InternetAddress.loopbackIPv4.address}:${server.port}/';
        return InAppWebView(
          initialUrlRequest: URLRequest(url: WebUri(url)),
          initialSettings: InAppWebViewSettings(
            transparentBackground: true,
            useShouldOverrideUrlLoading: true,
          ),
          onWebViewCreated: (controller) {
            _controller = controller;
            controller.addJavaScriptHandler(
              handlerName: 'koraSuccess',
              callback: (args) => _onCheckoutSuccess(),
            );
            controller.addJavaScriptHandler(
              handlerName: 'koraFailed',
              callback: (args) => _onFailed(args.isNotEmpty ? args.first : null),
            );
            controller.addJavaScriptHandler(
              handlerName: 'koraClosed',
              callback: (args) {
                if (_status == _KoraCheckoutStatus.ready) NamidaNavigator.inst.popRoot();
              },
            );
            controller.addJavaScriptHandler(
              handlerName: 'koraPending',
              callback: (args) => _onPending(),
            );
          },
          shouldOverrideUrlLoading: (controller, action) async {
            final url = action.request.url;
            if (url == null) return NavigationActionPolicy.ALLOW;
            // -- keep the whole checkout, including bank 3DS redirects, inside the webview.
            if (url.scheme == 'http' || url.scheme == 'https') return NavigationActionPolicy.ALLOW;
            NamidaLinkUtils.openLink(url.toString());
            return NavigationActionPolicy.CANCEL;
          },
        );
    }
  }
}

class _StatusView extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String actionText;
  final void Function() onAction;

  const _StatusView({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionText,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48.0),
            const SizedBox(height: 12.0),
            NamidaText(title, style: NText.large),
            const SizedBox(height: 8.0),
            NamidaText(
              message,
              style: NText.medium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20.0),
            NamidaButton(
              text: actionText,
              onTap: onAction,
            ),
          ],
        ),
      ),
    );
  }
}
