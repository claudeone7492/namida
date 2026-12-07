import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:youtipie/youtipie.dart';

VideoStreamsResult _sample(String videoId) => VideoStreamsResult(
  videoId: videoId,
  client: InnertubeClients.values.first,
  audioStreams: const [
    AudioStream(
      itag: 140,
      codecInfo: CodecInfo(isAudio: true, container: 'mp4', codec: 'mp4a.40.2'),
      bitrate: 129000,
      sizeInBytes: 4000000,
      quality: 'medium',
      url: 'https://example.com/audio.m4a?expire=9999999999',
    ),
  ],
  info: VideoStreamInfo(id: videoId, title: 'Cached Song', channelName: 'Cached Channel', durSeconds: 200),
);

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('youtipie_cache_test');
    YoutiPie.cacheManager.init(root.path);
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('video streams survive a write/read round trip', () async {
    final entry = YoutiPie.cacheBuilder.forVideoStreams(videoId: 'abc123');
    expect(entry.canPersist, isTrue);
    expect(await entry.read(), isNull);

    expect(await entry.write(_sample('abc123')), isTrue);

    final cached = await entry.read();
    expect(cached, isNotNull);
    expect(cached!.videoId, 'abc123');
    expect(cached.client, InnertubeClients.values.first);
    expect(cached.audioStreams, hasLength(1));
    expect(cached.audioStreams.first.url, 'https://example.com/audio.m4a?expire=9999999999');
    expect(cached.info?.title, 'Cached Song');
    expect(cached.hasExpired(), isFalse);
  });

  test('entries older than maxPeriod read as misses but stay available as stale', () async {
    final entry = YoutiPie.cacheBuilder.forVideoStreams(videoId: 'old1');
    await entry.write(_sample('old1'));

    final strict = entry.withMaxPeriod(allowedDuration: Duration.zero);
    expect(await strict.read(), isNull);
    expect(strict.readSync(), isNull);
    expect(strict.readStale()?.videoId, 'old1');
  });

  test('delete removes the entry', () async {
    final entry = YoutiPie.cacheBuilder.forStreamInfoItem(videoId: 'gone1');
    await entry.write(_sample('gone1').info!.toStreamInfoItem());
    expect(entry.readSync(), isNotNull);

    await entry.delete();
    expect(entry.readSync(), isNull);
  });

  test('CacheDetailsBase walks entries and extracts json paths', () async {
    await YoutiPie.cacheBuilder.forVideoStreams(videoId: 'walk1').write(_sample('walk1'));

    final db = CacheDetailsBase(YoutiPieSection.videoStreams, null, () => null);
    final rows = <String, List<Object?>>{};
    db.loadEverythingExtractedSync(
      const [r'$.info.title', r'$.info.channelName'],
      (key, values) => rows[key] = values,
    );

    expect(rows.keys, contains('walk1'));
    expect(rows['walk1'], ['Cached Song', 'Cached Channel']);
    expect(db.readAllMapsSync(const ['walk1']), hasLength(1));
    expect(db.readAllMapsSync(const ['missing']), isEmpty);
  });

  test('entries are scoped per account', () async {
    String? account;
    CacheBuilder.accountId = () => account;

    final anon = YoutiPie.cacheBuilder.forVideoStreams(videoId: 'scoped');
    await anon.write(_sample('scoped'));
    expect(await anon.read(), isNotNull);

    account = 'user-1';
    expect(await YoutiPie.cacheBuilder.forVideoStreams(videoId: 'scoped').read(), isNull);

    CacheBuilder.accountId = () => null;
  });
}
