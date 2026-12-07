import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:namida/core/boss_audiomack.dart';
import 'package:youtipie/youtipie.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yte;
import 'package:youtipie/src/innertube_meta.dart';

void main() {
  test('audiomack resolves a fresh stream', () async {
    const path = 'https://audiomack.com/boss_blingzs/song/eziukwu?boss_id=79887778';
    final uri = await BossAudiomack.resolveStreamUri(path);
    // ignore: avoid_print
    print('AUDIOMACK uri=${uri?.host}');
    expect(uri, isNotNull);
  });

  test('staged youtube resolution', () async {
    const id = 'CCHdMIEGaaM';
    final sw = Stopwatch();

    sw.start();
    try {
      final meta = await InnerTubeMeta.fetch(id).timeout(const Duration(seconds: 30));
      // ignore: avoid_print
      print('META title=${meta?.title} ms=${sw.elapsedMilliseconds}');
    } catch (e) {
      // ignore: avoid_print
      print('META failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
    }

    sw.reset();
    try {
      final r = await InnerTubeHttp.get('https://www.youtube.com/oembed?url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3DCCHdMIEGaaM&format=json').timeout(const Duration(seconds: 20));
      // ignore: avoid_print
      print('OEMBED status=${r.statusCode} ms=${sw.elapsedMilliseconds}');
    } catch (e) {
      // ignore: avoid_print
      print('OEMBED failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
    }
    sw.reset();
    try {
      final r = await InnerTubeHttp.post(innerTubeClients.first, 'player', {'videoId': id}).timeout(const Duration(seconds: 20));
      // ignore: avoid_print
      print('PLAYERPOST status=${r.statusCode} ms=${sw.elapsedMilliseconds}');
    } catch (e) {
      // ignore: avoid_print
      print('PLAYERPOST failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
    }

    for (final client in innerTubeClients.take(4)) {
      sw.reset();
      try {
        final r = await InnerTubeHttp.post(client, 'player', {'videoId': id}).timeout(const Duration(seconds: 15));
        // ignore: avoid_print
        print('CLIENT ${client.name} status=${r.statusCode} ms=${sw.elapsedMilliseconds}');
      } catch (e) {
        // ignore: avoid_print
        print('CLIENT ${client.name} failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
      }
    }

    sw.reset();
    try {
      final resolved = await InnerTubePlayer.resolve(id).timeout(const Duration(seconds: 40));
      // ignore: avoid_print
      print('RESOLVE playability=${resolved.playability} audio=${resolved.audio.length} ms=${sw.elapsedMilliseconds}');
    } catch (e) {
      // ignore: avoid_print
      print('RESOLVE failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
    }

    sw.reset();
    try {
      final full = await YoutubeBackend.fetchStreams(id, InnertubeClients.tv_samsung).timeout(const Duration(seconds: 60));
      // ignore: avoid_print
      print('FULLSTREAMS status=${full.playability.status} audio=${full.audioStreams.length} video=${full.videoStreams.length} mixed=${full.mixedStreams.length} hls=${full.hlsManifestUrl != null} ms=${sw.elapsedMilliseconds}');
    } catch (e) {
      // ignore: avoid_print
      print('FULLSTREAMS failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
    }

    try {
      final full = await YoutubeBackend.fetchStreams(id, InnertubeClients.tv_samsung).timeout(const Duration(seconds: 60));
      final url = full.audioStreams.first.url ?? '';
      final req = await HttpClient().getUrl(Uri.parse(url));
      req.headers.set('range', 'bytes=0-1023');
      final resp = await req.close();
      final bytes = await resp.fold<int>(0, (sum, chunk) => sum + chunk.length);
      // ignore: avoid_print
      print('AUDIOURL host=${Uri.parse(url).host} status=${resp.statusCode} ctype=${resp.headers.contentType} bytes=$bytes');
    } catch (e) {
      // ignore: avoid_print
      print('AUDIOURL failed ${e.runtimeType}');
    }

    sw.reset();
    try {
      final manifest = await yte.YoutubeExplode().videos.streams.getManifest(id, requireWatchPage: false).timeout(const Duration(seconds: 30));
      // ignore: avoid_print
      print('MANIFEST audio=${manifest.audioOnly.length} hls=${manifest.hls.length} ms=${sw.elapsedMilliseconds}');
    } catch (e) {
      // ignore: avoid_print
      print('MANIFEST failed ${e.runtimeType} ms=${sw.elapsedMilliseconds}');
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
