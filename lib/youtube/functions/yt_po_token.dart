import 'dart:async';
import 'dart:convert';

import 'package:youtipie/youtipie.dart' show InnerTubeClient, InnerTubeHttp;

import 'yt_js_challenge.dart';

/// Mints PO tokens by running YouTube's BotGuard VM in the shared headless
/// WebView.
///
/// The flow mirrors bgutils: fetch an `att/get` challenge, load the interpreter,
/// snapshot it, exchange the snapshot for an integrity token. Any step that the
/// VM does not expose cleanly ends the flow with `null`, and the player request
/// then goes out without a token instead of failing.
class BotGuardPoTokenProvider {
  BotGuardPoTokenProvider({this.cacheTtl = const Duration(hours: 6)});

  final Duration cacheTtl;
  final _cache = <String, ({String token, DateTime at})>{};
  final _inFlight = <String, Future<String?>>{};
  bool _disabled = false;

  Future<String?> call(String videoId, InnerTubeClient client) {
    if (_disabled) return Future.value();
    final key = '${client.name}:$videoId';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < cacheTtl) return Future.value(hit.token);
    // Returning the removed future from whenComplete would make it wait on
    // itself and never complete.
    return _inFlight[key] ??= _mint(key).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  Future<String?> _mint(String key) async {
    try {
      final raw = await YoutubeJsRuntime.instance.eval(_harness);
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final token = decoded['token'];
      if (token is! String || token.isEmpty) return null;
      _cache[key] = (token: token, at: DateTime.now());
      return token;
    } catch (_) {
      // A broken VM must not retry on every play; fall back permanently for
      // this session and let client rotation carry the request.
      _disabled = true;
      return null;
    }
  }

  static const _harness = r'''
(async () => {
  try {
    const clientVersion = '2.20260101.00.00';
    const challengeResponse = await fetch('https://www.youtube.com/youtubei/v1/att/get?prettyPrint=false', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        context: { client: { clientName: 'WEB', clientVersion, hl: 'en', gl: 'US' } },
        engagementType: 'ENGAGEMENT_TYPE_UNBOUND',
      }),
    }).then((r) => r.json());
    const challenge = challengeResponse.bgChallenge;
    if (!challenge) return JSON.stringify({ error: 'no bgChallenge' });

    const interpreterUrl = 'https://www.youtube.com' +
      challenge.interpreterUrl.privateDoNotAccessOrElseTrustedResourceUrlWrappedValue;
    if (!window[challenge.globalName]) {
      await new Promise((resolve, reject) => {
        const script = document.createElement('script');
        script.src = interpreterUrl;
        script.onload = () => resolve();
        script.onerror = () => reject(new Error('interpreter load failed'));
        document.head.appendChild(script);
      });
    }

    const interpreter = window[challenge.globalName];
    if (typeof interpreter !== 'function') return JSON.stringify({ error: 'interpreter missing' });

    const vm = await interpreter({
      program: challenge.program,
      globalName: challenge.globalName,
      globalObject: globalThis,
    });

    const webPoSignalOutput = [];
    const snapshot = vm.snapshot || vm.a || Object.values(vm).find((value) => typeof value === 'function');
    if (typeof snapshot !== 'function') return JSON.stringify({ error: 'no snapshot', keys: Object.keys(vm) });

    const botguardResponse = await snapshot({ webPoSignalOutput });
    if (!botguardResponse) return JSON.stringify({ error: 'empty snapshot' });

    const integrity = await fetch('https://www.youtube.com/api/jnn/v1/GenerateIT', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-youtube-client-name': '1',
        'x-youtube-client-version': clientVersion,
      },
      body: JSON.stringify({
        botguardResponse,
        clientInfo: { clientName: '1', clientVersion },
      }),
    }).then((r) => r.json());

    const token = integrity.integrityToken || integrity.token || null;
    return JSON.stringify({ token, challengeId: challenge.challengeId || null });
  } catch (error) {
    return JSON.stringify({ error: String(error) });
  }
})()
''';
}

bool _installed = false;

/// Installs the BotGuard provider. Failures degrade to tokenless requests.
void installYoutubePoTokenProvider() {
  if (_installed) return;
  _installed = true;
  InnerTubeHttp.poTokenProvider = BotGuardPoTokenProvider().call;
}
