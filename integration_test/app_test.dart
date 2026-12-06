import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:namida/controller/player_controller.dart';
import 'package:namida/core/bandwidth/bandwidth_share.dart';
import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/main.dart' as app;
import 'package:namida/youtube/controller/youtube_info_controller.dart';
import 'package:namida/youtube/widgets/yt_video_card.dart';

Future<void> pumpFor(WidgetTester tester, Duration duration) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<bool> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    if (finder.evaluate().isNotEmpty) return true;
    await tester.pump(const Duration(milliseconds: 250));
  }
  return finder.evaluate().isNotEmpty;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first run consent, YouTube search and playback', (tester) async {
    app.runAppForIntegrationTest();
    await pumpFor(tester, const Duration(seconds: 12));

    // First run: the only way forward is the arrow in the configure card.
    final continueButton = find.byIcon(Broken.arrow_right);
    if (await waitFor(tester, continueButton, timeout: const Duration(seconds: 45))) {
      await tester.tap(continueButton.last);
      await pumpFor(tester, const Duration(seconds: 12));
    }

    final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList();
    print('visible text after startup: $texts');
    print('bandwidth: supported=${BandwidthShare.inst.supported} available=${BandwidthShare.inst.available} '
        'answered=${BandwidthShare.inst.answeredConsent} enabled=${BandwidthShare.inst.enabled} '
        'status=${BandwidthShare.inst.status}');

    // The cookie card is the regression: it must render before anything else.
    final accept = find.text('Accept');
    expect(await waitFor(tester, accept, timeout: const Duration(seconds: 45)), isTrue, reason: 'cookie consent card did not appear');
    expect(find.text('Cookies'), findsWidgets);
    await tester.tap(accept.first);
    await pumpFor(tester, const Duration(seconds: 3));
    expect(find.text('Accept'), findsNothing, reason: 'cookie consent card did not close');

    final snapshot = await const MethodChannel('namida/bandwidth_share').invokeMapMethod<String, dynamic>('snapshot');
    expect(snapshot?['answeredConsent'], isTrue, reason: 'accept was not persisted');
    expect(snapshot?['enabled'], isTrue, reason: 'accept did not opt in to background sharing');

    // YouTube tab in the glass navigation.
    final ytTab = find.bySemanticsLabel('YouTube');
    if (ytTab.evaluate().isNotEmpty) {
      await tester.tap(ytTab.first);
    } else {
      await tester.tap(find.byIcon(Broken.video_square).first);
    }
    await pumpFor(tester, const Duration(seconds: 3));

    // Open global search, switch to YouTube, run a query.
    await tester.tap(find.byIcon(Broken.search_normal).first);
    await pumpFor(tester, const Duration(seconds: 2));
    final ytSearchTab = find.text('YouTube');
    if (ytSearchTab.evaluate().isNotEmpty) {
      await tester.tap(ytSearchTab.last);
      await pumpFor(tester, const Duration(seconds: 1));
    }
    final field = find.byType(EditableText).first;
    await tester.enterText(field, 'lofi');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await pumpFor(tester, const Duration(seconds: 2));

    final cards = find.byType(YoutubeVideoCard);
    expect(await waitFor(tester, cards, timeout: const Duration(seconds: 45)), isTrue, reason: 'YouTube search returned no cards');

    // Open the first result and wait for the stream metadata the player needs.
    await tester.tap(cards.first);
    final end = DateTime.now().add(const Duration(seconds: 45));
    while (DateTime.now().isBefore(end)) {
      if (Player.inst.currentItem.value != null && (YoutubeInfoController.current.currentYTStreams.value?.audioStreams.isNotEmpty ?? false)) break;
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(Player.inst.currentItem.value, isNotNull, reason: 'tapping a result did not start playback');
    final streams = YoutubeInfoController.current.currentYTStreams.value;
    expect(streams, isNotNull, reason: 'streams were not fetched');
    expect(streams!.audioStreams, isNotEmpty, reason: 'no audio stream was available');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
