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

  @override
  Map<String, Object?> toMap() => {
    'videoId': videoId,
    'audioStreams': audioStreams.map((item) => item.toMap()).toList(),
    'videoStreams': videoStreams.map((item) => item.toMap()).toList(),
    'mixedStreams': mixedStreams.map((item) => item.toMap()).toList(),
    if (info != null) 'info': info!.toMap(),
  };
}

class StreamFailureReport {
  const StreamFailureReport([this.message = 'No playable YouTube streams were returned.']);

  final String message;

  String toText() => message;
}
