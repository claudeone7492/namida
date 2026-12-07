import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:namida/core/boss_audiomack.dart';

void main() {
  test('resolveStreamUri returns a playable url for catalog paths', () async {
    for (final song in BossAudiomack.songs.take(3)) {
      final path = BossAudiomack.pathFor(song);
      final sw = Stopwatch()..start();
      final uri = await BossAudiomack.resolveStreamUri(path);
      final status = uri == null ? null : await _status(uri);
      // ignore: avoid_print
      print('AUDIOMACK ${song.title} -> ${uri?.host} status=$status ms=${sw.elapsedMilliseconds}');
      expect(uri, isNotNull, reason: 'no signed url for $path');
      expect(status, anyOf(200, 206));
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}

Future<int?> _status(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(uri);
    request.headers.set('range', 'bytes=0-1023');
    final response = await request.close().timeout(const Duration(seconds: 20));
    await response.drain<void>();
    return response.statusCode;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}
