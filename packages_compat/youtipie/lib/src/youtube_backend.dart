import 'dart:io';

import 'package:youtube_explode_dart/src/reverse_engineering/challenges/js_challenge.dart' as yte_challenge;
import 'package:youtube_explode_dart/youtube_explode_dart.dart' as yte;

import '../class/channels/channel_info.dart';
import '../class/channels/channel_page_about.dart';
import '../class/channels/channel_page_result.dart';
import '../class/channels/channel_tab.dart';
import '../class/channels/channel_tab_result.dart';
import '../class/chunks/history_chunk.dart';
import '../class/publish_time.dart';
import '../class/result_wrapper/feed_result.dart';
import '../class/result_wrapper/playlist_result.dart';
import '../class/result_wrapper/related_videos_result.dart';
import '../class/result_wrapper/search_result.dart';
import '../class/search_filters.dart';
import '../class/search_suggestion_info.dart';
import '../class/stream_info_item/stream_info_item.dart';
import '../class/streams/audio_stream.dart';
import '../class/streams/audio_track.dart' as yt;
import '../class/streams/codec_info.dart';
import '../class/streams/video_stream.dart';
import '../class/streams/video_stream_info.dart';
import '../class/streams/video_streams_result.dart';
import '../class/thumbnail.dart';
import '../class/videos/video_info.dart';
import '../class/videos/video_playability.dart';
import '../class/videos/video_result.dart';
import '../class/youtipie_description/youtipie_description.dart';
import '../class/youtipie_feed/channel_info_item.dart';
import '../class/youtipie_feed/playlist_info_item.dart';
import '../class/youtipie_feed/yt_feed_base.dart';
import '../core/http.dart';
import 'core/innertube_api.dart';
import 'core/renderers.dart';
import 'innertube_client.dart';
import 'innertube_meta.dart';
import 'innertube_player.dart';
import 'sabr/sabr_server.dart';

yte.YoutubeExplode? _ytWithSolver;
final yte.YoutubeExplode _ytDefault = yte.YoutubeExplode();

/// The instance every resolve goes through; swapped once a JS solver is set.
yte.YoutubeExplode get _yt => _ytWithSolver ?? _ytDefault;

/// Installs a JS challenge solver (signature + n deciphering). Flutter apps
/// back this with a headless WebView; without it ciphered formats stay
/// unplayable and throttled URLs keep their `n` parameter.
/// Routes SABR-only player responses through a loopback HTTP server.
void enableSabr() {
  InnerTubePlayer.sabrUrlProvider = SabrAudioServer.urlFor;
}

void configureJsChallengeSolver(yte_challenge.BaseJSChallengeSolver? solver) {
  _ytWithSolver = solver == null ? null : yte.YoutubeExplode(jsSolver: solver);
  InnerTubePlayer.configureSolver(solver);
}

String? _compactCount(int? value) {
  if (value == null) return null;
  if (value >= 1000000000) return '${(value / 1000000000).toStringAsFixed(1)}B';
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}M';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}K';
  return '$value';
}

int? _parseDuration(String? text) {
  if (text == null || text.isEmpty) return null;
  final parts = text.split(':').map(int.tryParse).toList();
  if (parts.any((part) => part == null)) return null;
  if (parts.length == 3) return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
  if (parts.length == 2) return parts[0]! * 60 + parts[1]!;
  return parts.first;
}

List<YoutiPieThumbnail> _thumbs(Iterable<yte.Thumbnail>? source, {String? fallback}) {
  final result = <YoutiPieThumbnail>[];
  for (final thumb in source ?? const <yte.Thumbnail>[]) {
    result.add(YoutiPieThumbnail(url: thumb.url.toString(), width: thumb.width, height: thumb.height));
  }
  if (result.isEmpty && fallback != null) {
    result.add(YoutiPieThumbnail(url: fallback, width: 480, height: 360));
  }
  return result;
}

YoutiPieThumbnail? _thumb(String? url) => url == null || url.isEmpty ? null : YoutiPieThumbnail(url: url);

VideoStreamInfo _videoStreamInfo(yte.Video video) => VideoStreamInfo(
  id: video.id.value,
  title: video.title,
  durSeconds: video.duration?.inSeconds,
  keywords: video.keywords.toList(),
  channelName: video.author,
  channelId: video.channelId.value,
  description: video.description,
  thumbnails: _thumbs(null, fallback: video.thumbnails.highResUrl),
  viewsCount: video.engagement.viewCount,
  isLiveNow: video.isLive,
  isLiveContent: video.isLive,
  publishDate: video.publishDate == null ? const PublishTime.unknown() : PublishTime(video.publishDate, isApproximate: true),
  uploadDate: video.uploadDate == null ? const PublishTime.unknown() : PublishTime(video.uploadDate, isApproximate: true),
);

List<YoutiPieThumbnail> _metaThumbs(VideoMeta meta) => [
  for (final thumb in meta.thumbnails) YoutiPieThumbnail(url: thumb.url, width: thumb.width, height: thumb.height),
];

YoutiPieVideoInfo _videoInfoFromVideo(yte.Video video) => YoutiPieVideoInfo(
  id: video.id.value,
  title: video.title,
  channelId: video.channelId.value,
  channelName: video.author,
  publishedAt: video.publishDate == null ? const PublishTime.unknown() : PublishTime(video.publishDate, isApproximate: true),
  durSeconds: video.duration?.inSeconds,
  description: YoutipieDescription(rawText: video.description),
  engagement: VideoEngagement(likesCount: video.engagement.likeCount),
  viewsCount: video.engagement.viewCount,
  viewsText: _compactCount(video.engagement.viewCount),
  viewCountTextShort: _compactCount(video.engagement.viewCount),
  viewCountTextLong: video.engagement.viewCount.toString(),
);

VideoStreamInfo _streamInfoFromMeta(VideoMeta meta) => VideoStreamInfo(
  id: meta.id,
  title: meta.title,
  durSeconds: meta.durationSeconds,
  channelName: meta.channelName,
  channelId: meta.channelId,
  description: meta.description,
  thumbnails: _metaThumbs(meta),
  viewsCount: meta.viewCount,
  isLiveNow: meta.isLive,
  isLiveContent: meta.isLive,
  publishDate: meta.publishDate == null ? const PublishTime.unknown() : PublishTime(meta.publishDate, isApproximate: true),
  uploadDate: meta.uploadDate == null ? const PublishTime.unknown() : PublishTime(meta.uploadDate, isApproximate: true),
);

YoutiPieVideoInfo _videoInfoFromMeta(VideoMeta meta) => YoutiPieVideoInfo(
  id: meta.id,
  title: meta.title,
  channelId: meta.channelId,
  channelName: meta.channelName,
  publishedAt: meta.publishDate == null ? const PublishTime.unknown() : PublishTime(meta.publishDate, isApproximate: true),
  durSeconds: meta.durationSeconds,
  description: meta.description == null ? null : YoutipieDescription(rawText: meta.description!),
  viewsCount: meta.viewCount,
  viewsText: _compactCount(meta.viewCount),
  viewCountTextShort: _compactCount(meta.viewCount),
  viewCountTextLong: meta.viewCount?.toString(),
);

StreamInfoItem _streamInfoItem(yte.Video video) => StreamInfoItem(
  id: video.id.value,
  title: video.title,
  shortDescription: video.description,
  channel: ChannelInfoItem(
    id: video.channelId.value,
    title: video.author,
    thumbnails: const [],
  ),
  publishedFromText: video.uploadDateRaw ?? '',
  publishedAt: video.uploadDate == null ? const PublishTime.unknown() : PublishTime(video.uploadDate, isApproximate: true),
  durSeconds: video.duration?.inSeconds,
  durText: video.duration?.toString(),
  viewsText: _compactCount(video.engagement.viewCount),
  viewsCount: video.engagement.viewCount,
  isActuallyShortContent: video.duration != null && video.duration!.inSeconds <= 60,
);

StreamInfoItem _searchVideo(yte.SearchVideo video) {
  final duration = _parseDuration(video.duration);
  return StreamInfoItem(
    id: video.id.value,
    title: video.title,
    shortDescription: video.description,
    channel: ChannelInfoItem(id: video.channelId, title: video.author),
    publishedFromText: video.uploadDate ?? '',
    publishedAt: const PublishTime.unknown(),
    durSeconds: duration,
    durText: video.duration,
    viewsText: _compactCount(video.viewCount),
    viewsCount: video.viewCount,
    isActuallyShortContent: duration != null && duration <= 60,
    liveThumbs: _thumbs(video.thumbnails),
  );
}

/// Range request against a stream URL. Cheap (two bytes) and decisive: a URL
/// with an untransformed `n` answers 403 here and would fail in the player.
Future<bool> _isPlayableUrl(String? url) async {
  if (url == null || url.isEmpty) return false;
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  try {
    final request = await client.getUrl(Uri.parse(url));
    request.headers.set('range', 'bytes=0-1');
    final response = await request.close().timeout(const Duration(seconds: 8));
    await response.drain<void>();
    return response.statusCode == 200 || response.statusCode == 206;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

AudioStream _audioStream(yte.AudioStreamInfo stream, Duration? duration) {
  // HLS audio arrives as a playlist: its mime type describes the container,
  // not the audio codec, and every track is AAC in an MPEG-TS/MP4 wrapper.
  final isPlaylist = stream.codec.mimeType.contains('mpegurl');
  final codec = isPlaylist ? 'mp4a.40.2' : (stream.codec.parameters['codecs'] ?? stream.codec.mimeType);
  return AudioStream(
    itag: stream.tag,
    codecInfo: CodecInfo(isAudio: true, container: isPlaylist ? 'mp4' : stream.container.name, codec: codec),
    bitrate: stream.bitrate.bitsPerSecond,
    sizeInBytes: stream.size.totalBytes,
    quality: stream.qualityLabel,
    duration: duration,
    url: stream.url.toString(),
    audioTrack: stream.audioTrack == null
        ? null
        : yt.AudioTrack(
            langCode: stream.audioTrack!.id,
            displayName: stream.audioTrack!.displayName,
            id: stream.audioTrack!.id,
            isDefault: stream.audioTrack!.audioIsDefault,
          ),
  );
}

VideoStream _videoStream(yte.VideoStreamInfo stream, Duration? duration) {
  final codec = stream.codec.parameters['codecs'] ?? stream.codec.mimeType;
  return VideoStream(
    itag: stream.tag,
    codecInfo: CodecInfo(isAudio: false, container: stream.container.name, codec: codec),
    bitrate: stream.bitrate.bitsPerSecond,
    sizeInBytes: stream.size.totalBytes,
    quality: stream.qualityLabel,
    duration: duration,
    url: stream.url.toString(),
    width: stream.videoResolution.width,
    height: stream.videoResolution.height,
    fps: stream.framerate.framesPerSecond.toInt(),
    qualityLabel: stream.qualityLabel,
  );
}

class YoutubeBackend {
  const YoutubeBackend._();

  /// The settings enum exposes a single TV profile; map it onto the catalog.
  static InnerTubeClient? _preferredClient(InnertubeClients client) => switch (client) {
    InnertubeClients.tv_samsung => innerTubeClients.firstWhere((entry) => entry.name == 'TVHTML5_SIMPLY_EMBEDDED_PLAYER'),
  };

  static Future<VideoStreamsResult> fetchStreams(
    String videoId,
    InnertubeClients client, {
    bool isMusic = false,
    bool isLive = false,
    bool isEmbedded = false,
  }) async {
    yte.Video? video;
    try {
      video = await _yt.videos.get(videoId);
    } catch (_) {}
    // The watch page is the first casualty of YouTube's bot checks; metadata
    // still has to reach the player, so recover it through InnerTube/oEmbed.
    final meta = video == null ? await InnerTubeMeta.fetch(videoId) : null;
    final info = video != null ? _videoStreamInfo(video) : (meta != null ? _streamInfoFromMeta(meta) : null);

    // Primary path: the InnerTube player endpoint. It never touches the watch
    // page and rotates through client identities until one returns streams.
    final resolved = await InnerTubePlayer.resolve(
      videoId,
      preferred: _preferredClient(client),
      contentKind: ClientSelection.infer(isMusic: isMusic, isLive: isLive, isEmbedded: isEmbedded),
    );
    // A muxed-only answer is not playable by the audio pipeline: the player
    // asks for audio streams, finds none, and the screen stays silent with no
    // error. Only take the fast path when audio-only streams came back; the
    // manifest fallback below yields proper audio tracks.
    // InnerTube can hand back a URL whose `n` parameter was never transformed;
    // googlevideo answers those with 403 and the player goes silent. Probe the
    // top audio track before trusting the answer, and fall back to the manifest
    // (whose URLs carry a resolved `n`) when it is not playable.
    if (resolved.audio.isNotEmpty && await _isPlayableUrl(resolved.audio.first.url)) {
      return VideoStreamsResult(
        videoId: videoId,
        client: client,
        audioStreams: resolved.audio,
        videoStreams: resolved.video,
        mixedStreams: resolved.mixed,
        info: info,
        hlsManifestUrl: resolved.hlsManifestUrl,
        dashManifestUrl: resolved.dashManifestUrl,
        playability: const VideoPlayabilty(status: VideoPlayabiltyStatus.ok),
      );
    }

    try {
      final manifest = await _yt.videos.streams.getManifest(videoId, requireWatchPage: false);
      final duration = video?.duration ??
          (meta?.durationSeconds == null ? null : Duration(seconds: meta!.durationSeconds!)) ??
          (resolved.audio.isEmpty ? null : resolved.audio.first.duration) ??
          (resolved.video.isEmpty ? null : resolved.video.first.duration);
      // HLS variants survive YouTube's bot checks when the direct URLs return 403.
      final hlsAudio = manifest.hls.whereType<yte.HlsAudioStreamInfo>().toList();
      final hlsVideo = manifest.hls.whereType<yte.HlsVideoStreamInfo>().toList();
      final hlsMuxed = manifest.hls.whereType<yte.HlsMuxedStreamInfo>().toList();
      final List<yte.AudioStreamInfo> audioStreams;
      final List<yte.VideoStreamInfo> videoStreams;
      if (hlsAudio.isNotEmpty) {
        audioStreams = hlsAudio;
      } else {
        audioStreams = manifest.audioOnly.whereType<yte.AudioStreamInfo>().toList();
      }
      if (hlsVideo.isNotEmpty) {
        videoStreams = hlsVideo;
      } else {
        videoStreams = manifest.videoOnly.whereType<yte.VideoStreamInfo>().toList();
      }
      final audio = audioStreams.isNotEmpty
          ? audioStreams.map((stream) => _audioStream(stream, duration)).toList()
          : resolved.audio;
      final videoOnly = videoStreams.map((stream) => _videoStream(stream, duration)).toList();
      final manifestMixed = (hlsMuxed.isNotEmpty ? hlsMuxed : manifest.muxed.whereType<yte.VideoStreamInfo>())
          .map((stream) => _videoStream(stream, duration))
          .toList();
      final mixed = manifestMixed.isNotEmpty ? manifestMixed : resolved.mixed;
      final hasStreams = audio.isNotEmpty || videoOnly.isNotEmpty || mixed.isNotEmpty;
      return VideoStreamsResult(
        videoId: videoId,
        client: client,
        audioStreams: audio,
        videoStreams: videoOnly,
        mixedStreams: mixed,
        info: info,
        playability: VideoPlayabilty(
          status: hasStreams ? VideoPlayabiltyStatus.ok : VideoPlayabiltyStatus.unavailable,
          reason: hasStreams ? null : 'No playable streams',
        ),
        failureReport: hasStreams
            ? null
            : StreamFailureReport(
                message: 'No playable YouTube streams were returned.',
                kind: StreamFailureKind.noStreams,
                attempts: InnerTubePlayer.lastAttempts,
              ),
      );
    } catch (error) {
      final reason = resolved.playability.reason ?? '$error';
      return VideoStreamsResult(
        videoId: videoId,
        client: client,
        info: info,
        playability: VideoPlayabilty(status: VideoPlayabiltyStatus.unavailable, reason: reason),
        failureReport: StreamFailureReport(
          message: 'Could not resolve YouTube streams: $reason',
          kind: StreamFailureKind.unknown,
          attempts: InnerTubePlayer.lastAttempts,
        ),
      );
    }
  }

  static Future<YoutiPieVideoPageResult> fetchVideoPage(String videoId) async {
    yte.Video? video;
    try {
      video = await _yt.videos.get(videoId);
    } catch (_) {}
    if (video != null) {
      return YoutiPieVideoPageResult(
        videoId: videoId,
        videoInfo: _videoInfoFromVideo(video),
        channelInfo: YoutiPieChannelInfo(
          id: video.channelId.value,
          title: video.author,
          thumbnails: const [],
        ),
      );
    }

    final meta = await InnerTubeMeta.fetch(videoId);
    if (meta == null) {
      // Nothing usable: an empty page keeps callers alive instead of throwing
      // and aborting playback before the streams are even requested.
      return YoutiPieVideoPageResult(videoId: videoId);
    }
    return YoutiPieVideoPageResult(
      videoId: videoId,
      videoInfo: _videoInfoFromMeta(meta),
      channelInfo: meta.channelId == null && meta.channelName == null
          ? null
          : YoutiPieChannelInfo(id: meta.channelId ?? '', title: meta.channelName ?? '', thumbnails: const []),
    );
  }

  static Future<YoutiPieRelatedVideosResult> fetchRelatedVideos(String videoId, bool userPersonalized) async {
    // `next` carries YouTube's own recommendation set; searching the title is
    // only a fallback for when the watch response is degraded.
    final response = await InnerTubeApi.next(videoId: videoId, auth: InnerTubeSession.isSignedIn);
    if (response != null) {
      final items = Renderers.feedItems(response).whereType<StreamInfoItem>().where((item) => item.id != videoId).toList();
      if (items.isNotEmpty) {
        return YoutiPieRelatedVideosResult(videoId: videoId, isPersonalized: userPersonalized, items: items);
      }
    }
    String? title;
    try {
      title = (await _yt.videos.get(videoId)).title;
    } catch (_) {
      title = (await InnerTubeMeta.fetch(videoId))?.title;
    }
    if (title == null || title.isEmpty) {
      return YoutiPieRelatedVideosResult(videoId: videoId, isPersonalized: userPersonalized, items: const []);
    }
    final results = await _yt.search.search(title);
    final items = results.where((item) => item.id.value != videoId).map(_streamInfoItem).toList();
    return YoutiPieRelatedVideosResult(
      videoId: videoId,
      isPersonalized: userPersonalized,
      items: items,
    );
  }

  static Future<YoutiPiePlaylistResult> fetchPlaylist(String playlistId) async {
    final playlist = await _yt.playlists.get(playlistId);
    final videos = await _yt.playlists.getVideos(playlistId).take(200).toList();
    return YoutiPiePlaylistResult(
      info: HostedPlaylistInfo(
        id: playlist.id.value,
        title: playlist.title,
        videosCount: playlist.videoCount,
        videosCountText: _compactCount(playlist.videoCount),
        description: playlist.description,
        uploader: ChannelInfoItem(id: '', title: playlist.author),
        viewsCount: playlist.engagement.viewCount,
        viewsCountText: _compactCount(playlist.engagement.viewCount),
        thumbnails: [YoutiPieThumbnail(url: playlist.thumbnails.highResUrl)],
      ),
      items: videos.map(_streamInfoItem).toList(),
    );
  }

  static Future<YoutiPieSearchResult> search(String query, YoutiPieSearchFilters filters) async {
    final filter = switch (filters.type) {
      YoutiPieSearchType.video => yte.TypeFilters.video,
      YoutiPieSearchType.channel => yte.TypeFilters.channel,
      YoutiPieSearchType.playlist => yte.TypeFilters.playlist,
      YoutiPieSearchType.movie => yte.TypeFilters.movie,
      YoutiPieSearchType.all => const yte.SearchFilter(''),
    };
    final results = await _yt.search.searchContent(query, filter: filter);
    final items = <YoutubeFeed>[];
    for (final result in results) {
      switch (result) {
        case yte.SearchVideo():
          items.add(_searchVideo(result));
        case yte.SearchPlaylist():
          items.add(
            PlaylistInfoItem(
              id: result.id.value,
              title: result.title,
              videosCount: result.videoCount,
              videosCountText: _compactCount(result.videoCount),
              thumbnails: _thumbs(result.thumbnails, fallback: 'https://i.ytimg.com/vi/${result.id.value}/hqdefault.jpg'),
            ),
          );
        case yte.SearchChannel():
          items.add(
            ChannelInfoItem(
              id: result.id.value,
              title: result.name,
              thumbnails: _thumbs(result.thumbnails),
            ),
          );
      }
    }
    return YoutiPieSearchResult(
      items: [YoutiPieHistoryChunk(title: 'Results', items: items)],
    );
  }

  static Future<List<SearchSuggestionInfo>> getSuggestions(String query) async {
    final suggestions = await _yt.search.getQuerySuggestions(query);
    return suggestions
        .map((text) => SearchSuggestionInfo(fullText: text))
        .toList();
  }

  static Future<YoutiPieFeedResult> fetchFeed() async {
    final videos = await _yt.search.search('music');
    return YoutiPieFeedResult(items: videos.map(_streamInfoItem).toList());
  }

  static Future<YoutiPieChannelPageResult> fetchChannelPage({String? channelId, String? handle}) async {
    final channel = handle != null && handle.isNotEmpty
        ? await _yt.channels.getByHandle(handle)
        : await _yt.channels.get(channelId ?? '');
    return YoutiPieChannelPageResult(
      id: channel.id.value,
      title: channel.title,
      subscribersCount: channel.subscribersCount,
      subscribersCountText: _compactCount(channel.subscribersCount),
      thumbnails: [if (_thumb(channel.logoUrl) case final logo?) logo],
      banners: [if (_thumb(channel.bannerUrl) case final banner?) banner],
      tabs: const [ChannelTab.videos],
    );
  }

  static Future<YoutiPieChannelTabResult> fetchChannelTab(String channelId) async {
    final uploads = await _yt.channels.getUploadsFromPage(channelId);
    return YoutiPieChannelTabResult(
      channelId: channelId,
      items: uploads.map(_streamInfoItem).toList(),
    );
  }

  static Future<ChannelPageAbout> fetchChannelAbout(String channelId) async {
    final about = await _yt.channels.getAboutPage(channelId);
    return ChannelPageAbout(
      description: about.description,
      subscriberCount: null,
      subscriberCountText: null,
      videoCount: null,
      videoCountText: null,
      viewCount: about.viewCount,
      viewCountText: _compactCount(about.viewCount),
      joinedText: about.joinDate?.toString(),
      country: about.country,
    );
  }
}

