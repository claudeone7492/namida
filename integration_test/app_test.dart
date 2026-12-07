import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:namida/class/lang.dart';
import 'package:namida/core/boss_audiomack.dart';
import 'package:namida/core/bandwidth/bandwidth_consent_sheet.dart';
import 'package:namida/core/bandwidth/bandwidth_share.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/core/translations/language.dart';
import 'package:youtipie/youtipie.dart';

Future<bool> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return true;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  await tester.pump(const Duration(milliseconds: 100));
  return finder.evaluate().isNotEmpty;
}

Future<int> _probe(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.getUrl(uri);
    request.headers.set('range', 'bytes=0-2047');
    final response = await request.close().timeout(const Duration(seconds: 30));
    await response.drain<void>();
    return response.statusCode;
  } finally {
    client.close(force: true);
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first run cookie consent is shown and accepted', (tester) async {
    Language.inst.update(language: NamidaLanguage.fromCode('en'));

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => NTheme(data: Theme.of(context), child: child!),
        home: Builder(
          builder: (context) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (context.mounted) unawaited(maybeShowCookiesConsent(context));
            });
            return const Scaffold(body: SizedBox.shrink());
          },
        ),
      ),
    );

    // The cookie card is the regression: it must render before anything else.
    final accept = find.text('Accept');
    expect(await waitFor(tester, accept), isTrue, reason: 'cookie consent card did not appear');
    expect(find.text('Cookies'), findsWidgets);
    expect(BandwidthShare.inst.answeredConsent, isFalse);

    await tester.tap(accept.first);
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Accept'), findsNothing, reason: 'cookie consent card did not close');

    final snapshot = await const MethodChannel('namida/bandwidth_share')
        .invokeMapMethod<String, dynamic>('snapshot')
        .timeout(const Duration(seconds: 10));
    expect(snapshot?['answeredConsent'], isTrue, reason: 'accept was not persisted');
    expect(snapshot?['enabled'], isTrue, reason: 'accept did not opt in to background sharing');
    expect(BandwidthShare.inst.answeredConsent, isTrue);
  }, timeout: const Timeout(Duration(minutes: 4)));

  testWidgets('streaming resolves metadata and playable audio', (tester) async {
    const audiomackPath = 'https://audiomack.com/boss_blingzs/song/eziukwu?boss_id=79887778';
    final audiomackUri = await BossAudiomack.resolveStreamUri(audiomackPath).timeout(const Duration(seconds: 30));
    expect(audiomackUri, isNotNull, reason: 'Audiomack returned no signed url');
    final audiomackStatus = await _probe(audiomackUri!);
    debugPrint('CI_STREAM audiomack status=$audiomackStatus');
    expect(audiomackStatus, anyOf(200, 206), reason: 'Audiomack stream is not playable');

    final streams = await YoutubeBackend.fetchStreams('CCHdMIEGaaM', InnertubeClients.tv_samsung).timeout(const Duration(seconds: 90));
    debugPrint(
      'CI_STREAM youtube status=${streams.playability.status} audio=${streams.audioStreams.length} '
      'video=${streams.videoStreams.length} mixed=${streams.mixedStreams.length} '
      'title=${streams.info?.title} reason=${streams.playability.reason}',
    );
    expect(streams.info?.title, isNotNull, reason: 'metadata did not resolve');
    expect(streams.audioStreams, isNotEmpty, reason: 'no audio streams resolved');
    final audioUri = Uri.tryParse(streams.audioStreams.first.url ?? '');
    expect(audioUri, isNotNull, reason: 'audio stream has no url');
    final audioStatus = await _probe(audioUri!);
    debugPrint('CI_STREAM youtube audio status=$audioStatus host=${audioUri.host}');
    expect(audioStatus, anyOf(200, 206), reason: 'audio url is not fetchable');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
