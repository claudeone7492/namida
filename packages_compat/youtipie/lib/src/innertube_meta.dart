import 'innertube_client.dart';

/// Metadata for a YouTube video, recovered without the watch page.
///
/// The watch page scrape (`YoutubeExplode.videos.get`) fails whenever YouTube
/// answers with a bot/consent page, which took down titles, artwork and the
/// whole play flow. This resolver asks the InnerTube `player` endpoint with a
/// rotating set of clients and falls back to oEmbed, which is not gated.
class VideoMeta {
  const VideoMeta({
    required this.id,
    required this.title,
    this.channelId,
    this.channelName,
    this.description,
    this.durationSeconds,
    this.viewCount,
    this.publishDate,
    this.uploadDate,
    this.isLive = false,
    this.thumbnails = const [],
    this.source = 'none',
  });

  final String id, title;
  final String? channelId, channelName, description;
  final int? durationSeconds, viewCount;
  final DateTime? publishDate, uploadDate;
  final bool isLive;
  final List<VideoMetaThumbnail> thumbnails;

  /// Which resolver produced this record: `player:<client>` or `oembed`.
  final String source;

  String get thumbnailUrl => thumbnails.isEmpty ? 'https://i.ytimg.com/vi/$id/hqdefault.jpg' : thumbnails.last.url;

  static List<String> urlsOf(VideoMeta meta) => meta.thumbnails.isEmpty
      ? ['https://i.ytimg.com/vi/${meta.id}/hqdefault.jpg']
      : meta.thumbnails.map((t) => t.url).toList();
}

class VideoMetaThumbnail {
  const VideoMetaThumbnail(this.url, this.width, this.height);
  final String url;
  final int width, height;
}

class InnerTubeMeta {
  InnerTubeMeta._();

  static const _ttl = Duration(minutes: 30);
  static final _cache = <String, ({VideoMeta meta, DateTime at})>{};
  static final _inFlight = <String, Future<VideoMeta?>>{};

  /// Metadata does not need the whole catalog; four profiles are plenty and
  /// keep the per-video request count down on list screens.
  static final _clients = innerTubeClients.take(4).toList();

  static VideoMeta? cached(String videoId) {
    final hit = _cache[videoId];
    if (hit == null) return null;
    if (DateTime.now().difference(hit.at) > _ttl) {
      _cache.remove(videoId);
      return null;
    }
    return hit.meta;
  }

  static void invalidate(String videoId) => _cache.remove(videoId);

  static void clear() => _cache.clear();

  static Future<VideoMeta?> fetch(String videoId) {
    if (videoId.isEmpty) return Future.value();
    final hit = cached(videoId);
    if (hit != null) return Future.value(hit);
    // The callback must not return the removed future: whenComplete waits for a
    // returned Future, and the removed entry is this very future, so returning
    // it deadlocks the request forever.
    return _inFlight[videoId] ??= _resolve(videoId).whenComplete(() {
      _inFlight.remove(videoId);
    });
  }

  static Future<VideoMeta?> _resolve(String videoId) async {
    // oEmbed answers fast and is never gated; the player endpoint adds
    // duration, views and dates but is the one that gets bot-checked.
    final results = await Future.wait([_fromOEmbed(videoId), _fromPlayer(videoId)]);
    final meta = results[1] ?? results[0];
    if (meta != null) _cache[videoId] = (meta: meta, at: DateTime.now());
    return meta;
  }

  static Future<VideoMeta?> _fromPlayer(String videoId) async {
    final answers = await Future.wait(_clients.map((client) => _query(client, videoId)));
    VideoMeta? best;
    for (final answer in answers) {
      if (answer == null) continue;
      // Prefer a record that carries duration: the seek bar needs it.
      if (best == null || (best.durationSeconds == null && answer.durationSeconds != null)) best = answer;
    }
    return best;
  }

  static Future<VideoMeta?> _query(InnerTubeClient client, String videoId) async {
    final response = await InnerTubeHttp.post(client, 'player', {
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    });
    if (!response.isOk) return null;
    return _parse(response.json as Map, videoId, 'player:${client.name}');
  }

  static VideoMeta? _parse(Map decoded, String videoId, String source) {
    final details = decoded['videoDetails'];
    if (details is! Map) return null;
    final title = details['title'];
    if (title is! String || title.isEmpty) return null;

    final microformat = decoded['microformat'];
    final renderer = microformat is Map ? microformat['playerMicroformatRenderer'] : null;
    final live = renderer is Map ? renderer['liveBroadcastDetails'] : null;

    return VideoMeta(
      id: details['videoId'] as String? ?? videoId,
      title: title,
      channelId: details['channelId'] as String?,
      channelName: details['author'] as String?,
      description: details['shortDescription'] as String?,
      durationSeconds: int.tryParse('${details['lengthSeconds']}'),
      viewCount: int.tryParse('${details['viewCount']}'),
      publishDate: _date(renderer is Map ? renderer['publishDate'] : null),
      uploadDate: _date(renderer is Map ? renderer['uploadDate'] : null),
      isLive: details['isLive'] == true || (live is Map && live['isLiveNow'] == true),
      thumbnails: _thumbnails(details['thumbnail']),
      source: source,
    );
  }

  static Future<VideoMeta?> _fromOEmbed(String videoId) async {
    final url = Uri.parse('https://www.youtube.com/oembed').replace(
      queryParameters: {
        'url': 'https://www.youtube.com/watch?v=$videoId',
        'format': 'json',
      },
    );
    final response = await InnerTubeHttp.get(url.toString());
    if (!response.isOk) return null;
    final decoded = response.json;
    if (decoded is! Map) return null;
    final title = decoded['title'];
    if (title is! String || title.isEmpty) return null;
    final authorUrl = decoded['author_url'] as String?;
    return VideoMeta(
      id: videoId,
      title: title,
      channelName: decoded['author_name'] as String?,
      channelId: _channelIdFromUrl(authorUrl),
      thumbnails: _thumbnails({
        'thumbnails': [
          if (decoded['thumbnail_url'] is String)
            {'url': decoded['thumbnail_url'], 'width': 480, 'height': 360},
        ],
      }),
      source: 'oembed',
    );
  }

  static List<VideoMetaThumbnail> _thumbnails(Object? thumbnail) {
    if (thumbnail is! Map) return const [];
    final list = thumbnail['thumbnails'];
    if (list is! List) return const [];
    return [
      for (final item in list)
        if (item is Map && item['url'] is String)
          VideoMetaThumbnail(
            item['url'] as String,
            int.tryParse('${item['width']}') ?? 0,
            int.tryParse('${item['height']}') ?? 0,
          ),
    ];
  }

  static DateTime? _date(Object? value) => value is String ? DateTime.tryParse(value) : null;

  static String? _channelIdFromUrl(String? url) {
    if (url == null) return null;
    final match = RegExp(r'/channel/([A-Za-z0-9_-]+)').firstMatch(url);
    return match?.group(1);
  }
}
