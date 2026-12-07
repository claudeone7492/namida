import '../../core/enum.dart';
import '../../core/http.dart';
import '../map_serializable.dart';
import '../thumbnail.dart';
import '../videos/video_playability.dart';
import 'audio_stream.dart';
import 'caption.dart';
import 'endscreens/endscreen_item_base.dart';
import 'video_stream.dart';
import 'video_stream_info.dart';

class VideoStreamsResult extends MapSerializable {
  const VideoStreamsResult({
    this.videoId = '',
    this.client,
    this.audioStreams = const [],
    this.videoStreams = const [],
    this.mixedStreams = const [],
    this.captions = const [],
    this.endscreens = const [],
    this.info,
    this.playability = const VideoPlayabilty(),
    this.hlsManifestUrl,
    this.dashManifestUrl,
    this.statsPlaybackUrl,
    this.statsWatchtimeUrl,
    this.loudnessDBData,
    this.overlay,
    this.failureReport,
  });

  final String videoId;
  final InnertubeClients? client;
  final List<AudioStream> audioStreams;
  final List<VideoStream> videoStreams;
  final List<VideoStream> mixedStreams;
  final List<Caption> captions;
  final List<EndScreenItemBase> endscreens;
  final VideoStreamInfo? info;
  final VideoPlayabilty playability;
  final String? hlsManifestUrl;
  final String? dashManifestUrl;
  final String? statsPlaybackUrl;
  final String? statsWatchtimeUrl;
  final ({double loudnessDb})? loudnessDBData;
  final ({List<YoutiPieThumbnail> overlays})? overlay;
  final StreamFailureReport? failureReport;

  Map<String, AudioStream> get audioStreamsOrganizedByLanguage {
    final result = <String, AudioStream>{};
    for (final stream in audioStreams) {
      result.putIfAbsent(stream.audioTrack?.id ?? 'und', () => stream);
    }
    return result;
  }

  static const _expiryMargin = Duration(minutes: 5);

  /// Seconds since epoch at which [url] stops working.
  ///
  /// Progressive URLs carry `?expire=<ts>`, but the manifest/HLS URLs that the
  /// player actually uses put it in the path (`.../expire/<ts>/...`) with no
  /// query string at all, so both shapes have to be read.
  static int? expiryOf(String? url) {
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    final fromQuery = int.tryParse(uri.queryParameters['expire'] ?? '');
    if (fromQuery != null) return fromQuery;
    final segments = uri.pathSegments;
    final index = segments.indexOf('expire');
    if (index >= 0 && index + 1 < segments.length) {
      final fromPath = int.tryParse(segments[index + 1]);
      if (fromPath != null) return fromPath;
    }
    final match = RegExp(r'(?:^|[/?&])expire[=/](\d+)').firstMatch(url);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  /// True when any playable URL is at or past its expiry, or when there is
  /// nothing playable at all. URLs without a readable expiry are treated as
  /// usable; anything within five minutes of expiring counts as expired.
  bool hasExpired() {
    final urls = <String>[
      if (hlsManifestUrl != null) hlsManifestUrl!,
      for (final stream in audioStreams)
        if (stream.url != null) stream.url!,
      for (final stream in mixedStreams)
        if (stream.url != null) stream.url!,
      for (final stream in videoStreams)
        if (stream.url != null) stream.url!,
    ];
    if (urls.isEmpty) return true;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    for (final url in urls) {
      final expire = expiryOf(url);
      if (expire == null) continue;
      if (now > expire - _expiryMargin.inSeconds) return true;
    }
    return false;
  }

  factory VideoStreamsResult.fromMap(Map<Object?, Object?> map) {
    final clientName = map['client'] as String?;
    InnertubeClients? client;
    if (clientName != null) {
      for (final candidate in InnertubeClients.values) {
        if (candidate.name == clientName) {
          client = candidate;
          break;
        }
      }
    }
    List<T> streams<T>(Object? raw, T Function(Map<Object?, Object?>) decode) =>
        (raw as List?)?.whereType<Map>().map((item) => decode(item.cast<Object?, Object?>())).toList() ?? const [];
    final info = map['info'];
    final playability = map['playability'];
    final messages = (playability is Map ? playability['messages'] : null) as List?;
    return VideoStreamsResult(
      videoId: map['videoId'] as String? ?? '',
      client: client,
      audioStreams: streams(map['audioStreams'], AudioStream.fromMap),
      videoStreams: streams(map['videoStreams'], VideoStream.fromMap),
      mixedStreams: streams(map['mixedStreams'], VideoStream.fromMap),
      info: info is Map ? VideoStreamInfo.fromMap(info.cast<Object?, Object?>()) : null,
      playability: playability is Map
          ? VideoPlayabilty(
              status: playability['status'] == VideoPlayabiltyStatus.ok.name
                  ? VideoPlayabiltyStatus.ok
                  : VideoPlayabiltyStatus.unavailable,
              reason: playability['reason'] as String?,
              messages: messages?.map((message) => '$message').toList(),
            )
          : const VideoPlayabilty(),
      hlsManifestUrl: map['hlsManifestUrl'] as String?,
      dashManifestUrl: map['dashManifestUrl'] as String?,
    );
  }

  @override
  Map<String, Object?> toMap() => {
    'videoId': videoId,
    'client': client?.name,
    'audioStreams': audioStreams.map((item) => item.toMap()).toList(),
    'videoStreams': videoStreams.map((item) => item.toMap()).toList(),
    'mixedStreams': mixedStreams.map((item) => item.toMap()).toList(),
    if (info != null) 'info': info!.toMap(),
    'playability': {
      'status': playability.status.name,
      if (playability.reason != null) 'reason': playability.reason,
      if (playability.messages != null) 'messages': playability.messages,
    },
    if (hlsManifestUrl != null) 'hlsManifestUrl': hlsManifestUrl,
    if (dashManifestUrl != null) 'dashManifestUrl': dashManifestUrl,
  };
}

/// Why a stream resolution failed, in a form that can be logged or shown.
enum StreamFailureKind { none, noStreams, ciphered, botCheck, loginRequired, ageRestricted, geoBlocked, unavailable, network, http, unknown }

/// One client's answer during a failed resolution.
class StreamAttempt {
  const StreamAttempt(this.client, this.kind, {this.detail});

  final String client;
  final StreamFailureKind kind;
  final String? detail;

  @override
  String toString() => detail == null ? '$client(${kind.name})' : '$client(${kind.name}: $detail)';
}

class StreamFailureReport {
  const StreamFailureReport({
    this.message = 'No playable YouTube streams were returned.',
    this.kind = StreamFailureKind.unknown,
    this.attempts = const [],
  });

  final String message;
  final StreamFailureKind kind;
  final List<StreamAttempt> attempts;

  StreamFailureReport withAttempts(List<StreamAttempt> value) =>
      StreamFailureReport(message: message, kind: kind, attempts: value);

  String toText() {
    if (attempts.isEmpty) return message;
    return '$message\nTried ${attempts.length} client(s): ${attempts.join(' -> ')}';
  }
}
