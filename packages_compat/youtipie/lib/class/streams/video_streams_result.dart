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

  /// A stream URL is only reusable while its `expire` query parameter is in
  /// the future. Treat anything expiring within five minutes as stale.
  bool hasExpired() {
    final url = audioStreams.isNotEmpty
        ? audioStreams.first.url
        : mixedStreams.isNotEmpty
        ? mixedStreams.first.url
        : videoStreams.isNotEmpty
        ? videoStreams.first.url
        : null;
    if (url == null) return true;
    final expire = int.tryParse(Uri.tryParse(url)?.queryParameters['expire'] ?? '');
    if (expire == null) return false;
    return DateTime.now().millisecondsSinceEpoch ~/ 1000 > expire - 300;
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
    return VideoStreamsResult(
      videoId: map['videoId'] as String? ?? '',
      client: client,
      audioStreams: streams(map['audioStreams'], AudioStream.fromMap),
      videoStreams: streams(map['videoStreams'], VideoStream.fromMap),
      mixedStreams: streams(map['mixedStreams'], VideoStream.fromMap),
      info: info is Map ? VideoStreamInfo.fromMap(info.cast<Object?, Object?>()) : null,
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
