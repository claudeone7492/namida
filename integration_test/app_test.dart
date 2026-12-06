import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:namida/core/bandwidth/bandwidth_share.dart';
import 'package:namida/main.dart' as app;

Future<bool> waitFor(WidgetTester tester, Finder finder, {Duration timeout = const Duration(seconds: 90)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return true;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  await tester.pump();
  return finder.evaluate().isNotEmpty;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first run cookie consent is shown and accepted', (tester) async {
    app.runAppForIntegrationTest();

    // The cookie card is the regression: it must render before anything else.
    final accept = find.text('Accept');
    expect(await waitFor(tester, accept), isTrue, reason: 'cookie consent card did not appear');
    expect(find.text('Cookies'), findsWidgets);
    expect(BandwidthShare.inst.answeredConsent, isFalse);

    await tester.tap(accept.first);
    await tester.pump();
    await Future<void>.delayed(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Accept'), findsNothing, reason: 'cookie consent card did not close');

    final snapshot = await const MethodChannel('namida/bandwidth_share').invokeMapMethod<String, dynamic>('snapshot');
    expect(snapshot?['answeredConsent'], isTrue, reason: 'accept was not persisted');
    expect(snapshot?['enabled'], isTrue, reason: 'accept did not opt in to background sharing');
    expect(BandwidthShare.inst.answeredConsent, isTrue);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
