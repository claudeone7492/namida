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

final yte.YoutubeExplode _yt = yte.YoutubeExplode();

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

AudioStream _audioStream(yte.AudioStreamInfo stream, Duration? duration) {
  final codec = stream.codec.parameters['codecs'] ?? stream.codec.mimeType;
  return AudioStream(
    itag: stream.tag,
    codecInfo: CodecInfo(isAudio: true, container: stream.container.name, codec: codec),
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

  static Future<VideoStreamsResult> fetchStreams(String videoId, InnertubeClients client) async {
    yte.Video? video;
    try {
      video = await _yt.videos.get(videoId);
    } catch (_) {}

    try {
      final manifest = await _yt.videos.streams.getManifest(videoId, requireWatchPage: false);
      final duration = video?.duration;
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
      final audio = audioStreams.map((stream) => _audioStream(stream, duration)).toList();
      final videoOnly = videoStreams.map((stream) => _videoStream(stream, duration)).toList();
      final mixed = (hlsMuxed.isNotEmpty ? hlsMuxed : manifest.muxed.whereType<yte.VideoStreamInfo>())
          .map((stream) => _videoStream(stream, duration))
          .toList();
      final hasStreams = audio.isNotEmpty || videoOnly.isNotEmpty || mixed.isNotEmpty;
      return VideoStreamsResult(
        videoId: videoId,
        client: client,
        audioStreams: audio,
        videoStreams: videoOnly,
        mixedStreams: mixed,
        info: video == null ? null : _videoStreamInfo(video),
        playability: VideoPlayabilty(
          status: hasStreams ? VideoPlayabiltyStatus.ok : VideoPlayabiltyStatus.unavailable,
          reason: hasStreams ? null : 'No playable streams',
        ),
        failureReport: hasStreams ? null : const StreamFailureReport('No playable YouTube streams were returned.'),
      );
    } catch (error) {
      return VideoStreamsResult(
        videoId: videoId,
        client: client,
        info: video == null ? null : _videoStreamInfo(video),
        playability: VideoPlayabilty(status: VideoPlayabiltyStatus.unavailable, reason: '$error'),
        failureReport: StreamFailureReport('Could not resolve YouTube streams: $error'),
      );
    }
  }

  static Future<YoutiPieVideoPageResult> fetchVideoPage(String videoId) async {
    final video = await _yt.videos.get(videoId);
    return YoutiPieVideoPageResult(
      videoId: videoId,
      videoInfo: YoutiPieVideoInfo(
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
      ),
      channelInfo: YoutiPieChannelInfo(
        id: video.channelId.value,
        title: video.author,
        thumbnails: const [],
      ),
    );
  }

  static Future<YoutiPieRelatedVideosResult> fetchRelatedVideos(String videoId, bool userPersonalized) async {
    final video = await _yt.videos.get(videoId);
    final results = await _yt.search.search(video.title);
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
