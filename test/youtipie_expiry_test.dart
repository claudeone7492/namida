import 'package:flutter_test/flutter_test.dart';
import 'package:youtipie/youtipie.dart';

VideoStreamsResult _result({String? url, String? hls, VideoPlayabiltyStatus status = VideoPlayabiltyStatus.ok}) => VideoStreamsResult(
  videoId: 'exp1',
  client: InnertubeClients.values.first,
  audioStreams: [
    if (url != null)
      AudioStream(
        itag: 140,
        codecInfo: const CodecInfo(isAudio: true, container: 'mp4', codec: 'mp4a.40.2'),
        bitrate: 129000,
        sizeInBytes: 4000000,
        quality: 'medium',
        url: url,
      ),
  ],
  playability: VideoPlayabilty(status: status),
  hlsManifestUrl: hls,
);

/// A manifest URL shaped like the ones googlevideo hands back for HLS: the
/// expiry lives in the path and there is no query string at all.
String _manifestUrl(int expireSeconds) =>
    'https://manifest.googlevideo.com/api/manifest/hls_playlist/expire/$expireSeconds/ei/abc123/ip/0.0.0.0/id/o-abc.1/itag/233/playlist/index.m3u8';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

  test('reads expiry out of the path', () {
    expect(VideoStreamsResult.expiryOf(_manifestUrl(1700000000)), 1700000000);
  });

  test('reads expiry out of the query string', () {
    expect(VideoStreamsResult.expiryOf('https://rr1---sn-abc.googlevideo.com/videoplayback?expire=1700000001&itag=140'), 1700000001);
  });

  test('returns null when there is no expiry to read', () {
    expect(VideoStreamsResult.expiryOf('https://example.com/audio.m4a'), isNull);
    expect(VideoStreamsResult.expiryOf(null), isNull);
  });

  test('a manifest url past its expiry is stale', () {
    expect(_result(url: _manifestUrl(now - 60)).hasExpired(), isTrue);
  });

  test('a manifest url expiring in a few minutes is already stale', () {
    expect(_result(url: _manifestUrl(now + 60)).hasExpired(), isTrue);
  });

  test('a manifest url expiring in an hour is usable', () {
    expect(_result(url: _manifestUrl(now + 3600)).hasExpired(), isFalse);
  });

  test('a query-style url past its expiry is stale', () {
    expect(_result(url: 'https://rr1---sn-abc.googlevideo.com/videoplayback?expire=${now - 60}').hasExpired(), isTrue);
  });

  test('an hls master url is checked too', () {
    expect(_result(url: _manifestUrl(now + 3600), hls: _manifestUrl(now - 60)).hasExpired(), isTrue);
  });

  test('nothing to play counts as expired', () {
    expect(_result().hasExpired(), isTrue);
  });

  test('urls without an expiry are not treated as stale', () {
    expect(_result(url: 'https://example.com/audio.m4a').hasExpired(), isFalse);
  });

  test('playability survives a map round trip', () {
    final original = _result(url: _manifestUrl(now + 3600), status: VideoPlayabiltyStatus.ok);
    final restored = VideoStreamsResult.fromMap(original.toMap());
    expect(restored.playability.status, VideoPlayabiltyStatus.ok);
    expect(restored.hasExpired(), isFalse);
    expect(restored.audioStreams.first.url, original.audioStreams.first.url);
  });

  test('an unavailable result stays unavailable after a round trip', () {
    final restored = VideoStreamsResult.fromMap(_result(status: VideoPlayabiltyStatus.unavailable).toMap());
    expect(restored.playability.status, VideoPlayabiltyStatus.unavailable);
  });
}
