import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:nampack/reactive/reactive.dart';

import 'cache_dir.dart';
import 'cipher_state.dart';
import 'innertube_meta.dart';
import 'innertube_player.dart';
import 'player_js.dart';

import '../class/cache_details.dart';
import '../class/streams/hls_variant.dart';
import '../class/channels/channel_info.dart';
import '../class/channels/channel_page_about.dart';
import '../class/channels/channel_page_result.dart';
import '../class/channels/channel_tab.dart';
import '../class/channels/channel_tab_result.dart';
import '../class/chunks/history_chunk.dart';
import '../class/comments/comment_info_item.dart';
import '../class/comments/comment_info_item_base.dart';
import '../class/execute_details.dart';
import '../class/feedback_menu_action.dart';
import '../class/items_sort.dart';
import '../class/map_serializable.dart';
import '../class/music/music_browse_endpoint.dart';
import '../class/notification_menu_action.dart';
import '../class/playlist_for_video.dart';
import '../class/related_videos_request_params.dart';
import '../class/result_wrapper/channel_user_result.dart';
import '../class/result_wrapper/comment_notification_result.dart';
import '../class/result_wrapper/comment_reply_result.dart';
import '../class/result_wrapper/comment_result.dart';
import '../class/result_wrapper/feed_result.dart';
import '../class/result_wrapper/feedback_holder.dart';
import '../class/result_wrapper/hashtag_result.dart';
import '../class/result_wrapper/history_result.dart';
import '../class/result_wrapper/list_wrapper_base.dart';
import '../class/result_wrapper/music_browse_result.dart';
import '../class/result_wrapper/music_search_result.dart';
import '../class/result_wrapper/notification_result.dart';
import '../class/result_wrapper/playlist_mix_result.dart';
import '../class/result_wrapper/playlist_result.dart';
import '../class/result_wrapper/playlist_result_base.dart';
import '../class/result_wrapper/playlist_user_result.dart';
import '../class/result_wrapper/related_videos_result.dart';
import '../class/result_wrapper/search_result.dart';
import '../class/result_wrapper/user_channels_all_videos_result.dart';
import '../class/search_filters.dart';
import '../class/search_suggestion_info.dart';
import '../class/sponsorblock_segment.dart';
import '../class/sponsorblock_segments_result.dart';
import '../class/stream_info_item/stream_info_item.dart';
import '../class/stream_info_item/stream_info_item_notification.dart';
import '../class/streams/hls_variant.dart';
import '../class/streams/video_streams_result.dart';
import '../class/thumbnail.dart';
import '../class/videos/missing_video_info.dart';
import '../class/videos/video_playability.dart';
import '../class/videos/heatmap.dart';
import '../class/videos/video_info.dart';
import '../class/videos/video_result.dart';
import '../class/youtipie_feed/playlist_info_item_user.dart';
import '../class/youtipie_feed/yt_feed_base.dart';
import '../core/enum.dart';
import '../class/music/music_top_result.dart';
import '../class/youtipie_feed/channel_info_item.dart';
import '../class/youtipie_feed/playlist_info_item.dart';
import '../core/http.dart';
import 'innertube_client.dart';
import 'core/innertube_api.dart';
import 'core/renderers.dart';
import 'youtube_backend.dart';

/// Tokens the app needs to undo a feedback action, keyed by video id.
final Map<String, String> _feedbackTokens = {};

class CacheBuilder {
  const CacheBuilder();

  /// Account id every entry is scoped by. Set by [YoutiPie] so signed-in and
  /// anonymous results never mix.
  static String? Function() accountId = () => null;

  CacheDetails<T> _entry<T>(YoutiPieSection section, String key, {T Function(Map<String, dynamic>)? fromMap, Map<String, Object?> Function(T)? toMap, Duration maxPeriod = const Duration(days: 30)}) {
    return CacheDetails<T>(
      section: section,
      key: key,
      accountId: () => accountId(),
      fromMap: fromMap,
      toMap: toMap,
      maxPeriod: maxPeriod,
    );
  }

  CacheDetails<YoutiPiePlaylistResult> forPlaylistVideos({required String playlistId}) => _entry(YoutiPieSection.streamInfoItem, 'playlist_$playlistId');
  CacheDetails<YoutiPieUserPlaylistsResult> forUserPlaylists() => _entry(YoutiPieSection.streamInfoItem, 'user_playlists');
  CacheDetails<YoutiPieFeedResult> forFeedItems() => _entry(YoutiPieSection.streamInfoItem, 'feed');
  CacheDetails<YoutiPieNotificationCommentResult> forNotificationComments({required String videoId, required String linkedCommentId}) =>
      _entry(YoutiPieSection.streamInfoItem, 'notification_comments_${videoId}_$linkedCommentId');
  CacheDetails<YoutiPieNotificationResult> forNotificationItems() => _entry(YoutiPieSection.streamInfoItem, 'notifications');
  CacheDetails<YoutiPieUserChannelsResult> forUserChannels() => _entry(YoutiPieSection.streamInfoItem, 'user_channels');
  CacheDetails<YoutiPieHistoryResult> forHistoryVideos() => _entry(YoutiPieSection.streamInfoItem, 'history');
  CacheDetails<YoutiPieUserChannelsAllVideosResult> forUserChannelsAllVideos() => _entry(YoutiPieSection.streamInfoItem, 'user_channels_all_videos');
  CacheDetails<YoutiPieChannelTabResult> forChannelTab({required String channelId, required ChannelTab tab}) =>
      _entry(YoutiPieSection.streamInfoItem, 'channel_tab_${channelId}_${tab.title}');
  CacheDetails<YoutiPieHashtagResult> forHashtag({required String params}) => _entry(YoutiPieSection.streamInfoItem, 'hashtag_$params');
  CacheDetails<YoutiPieMusicBrowseResult> forMusicBrowse({required YoutiPieMusicBrowseEndpoint endpoint}) =>
      _entry(YoutiPieSection.streamInfoItem, 'music_browse_${endpoint.browseId}');
  CacheDetails<YoutiPieCommentReplyResult> forCommentReplies({required String commentId}) =>
      _entry(YoutiPieSection.streamInfoItem, 'comment_replies_$commentId');
  CacheDetails<YoutiPieChannelPageResult> forChannel({required String channelId}) => _entry(YoutiPieSection.streamInfoItem, 'channel_$channelId');
  CacheDetails<ChannelPageAbout> forChannelAbout({required String channelId}) => _entry(YoutiPieSection.streamInfoItem, 'channel_about_$channelId');
  CacheDetails<MissingVideoInfo> forMissingInfo({required String videoId}) => _entry(
    YoutiPieSection.missingInfo,
    videoId,
    fromMap: MissingVideoInfo.fromMap,
    toMap: (value) => value.toMap(),
  );
  CacheDetails<StreamInfoItem> forStreamInfoItem({required String videoId}) => _entry(
    YoutiPieSection.streamInfoItem,
    videoId,
    fromMap: StreamInfoItem.fromMap,
    toMap: (value) => value.toMap(),
  );
  CacheDetails<YoutiPieVideoPageResult> forVideoPage({required String videoId}) => _entry(YoutiPieSection.streamInfoItem, 'video_page_$videoId');
  CacheDetails<VideoStreamsResult> forVideoStreams({required String videoId}) => _entry(
    YoutiPieSection.videoStreams,
    videoId,
    fromMap: VideoStreamsResult.fromMap,
    toMap: (value) => value.toMap(),
    maxPeriod: const Duration(days: 7),
  );
  CacheDetails<({int? dislikes})> forReturnYoutubeDislike({required String videoId}) => _entry(
    YoutiPieSection.missingInfo,
    'dislikes_$videoId',
    fromMap: (map) => (dislikes: map['dislikes'] as int?),
    toMap: (value) => {'dislikes': value.dislikes},
  );
  CacheDetails<YoutiPieMixPlaylistResult> forMixPlaylistVideos({required String mixId, required bool userPersonalized}) =>
      _entry(YoutiPieSection.streamInfoItem, 'mix_$mixId');
  CacheDetails<YoutiPieRelatedVideosResult> forRelatedVideos({required String videoId, required bool userPersonalized}) =>
      _entry(YoutiPieSection.streamInfoItem, 'related_$videoId');
  CacheDetails<YoutiPieCommentResult> forComments({required String videoId}) => _entry(YoutiPieSection.streamInfoItem, 'comments_$videoId');
}

class CacheManager {
  const CacheManager();

  static String? get directory => CacheDirectory.path;
  static set directory(String? path) => CacheDirectory.path = path;

  void init(String directory) => CacheManager.directory = directory;

  /// Drops every in-memory cache the backend keeps. On-disk entries stay; they
  /// are keyed by video id and re-validated when read.
  void closeAll() {
    InnerTubePlayer.clearCache();
    InnerTubeMeta.clear();
    PlayerJsCache.clear();
    MemoryCache.clearAll();
  }
}

class MemoryCache {
  const MemoryCache();

  final channelThumbnails = const ChannelThumbnailCache();

  static final Map<String, StreamInfoItem> _streamInfoItems = {};

  ({Map<String, StreamInfoItem> temp}) get streamInfoItem => (temp: _streamInfoItems);

  static void clearAll() {
    _streamInfoItems.clear();
    ChannelThumbnailCache.clear();
  }
}

class ChannelThumbnailCache {
  const ChannelThumbnailCache();

  static final Map<String, List<YoutiPieThumbnail>> _thumbnails = {};

  void add(YoutiPieChannelInfo? info) {
    if (info == null || info.id.isEmpty || info.thumbnails.isEmpty) return;
    _thumbnails[info.id] = info.thumbnails;
  }

  List<YoutiPieThumbnail>? get(String channelId) => _thumbnails[channelId];

  static void clear() => _thumbnails.clear();
}

class CipherService {
  const CipherService();

  /// A challenge solver is installed, which is what makes `sig`/`n` solvable.
  bool get isPrepared => CipherState.solverInstalled == BaseSolverFlag.installed;

  /// Hash of the player JS the last response pointed at.
  String? get jsPlayerVersion {
    final url = CipherState.lastPlayerUrl;
    if (url == null) return null;
    final match = RegExp(r'/player/([^/]+)/').firstMatch(url);
    return match?.group(1) ?? url.split('/').last;
  }

  /// `sts` from the last player response.
  int? get signatureTimestamp => CipherState.lastSignatureTimestamp;

  /// True when the last response needed a challenge the solver could not answer.
  bool get didFailedToExtractJsCode => CipherState.lastSolveFailed;

  /// True when the last response still carried ciphered formats.
  bool get sawCipheredFormats => CipherState.sawCipheredFormats;

  DateTime? get lastPreparedAt => CipherState.lastPreparedAt;

  /// Points the player-JS cache at [cacheDirectoryPath] and warms the JS of the
  /// last seen player. Returns whether challenges can be solved afterwards.
  Future<bool> prepareJSPlayer({required String cacheDirectoryPath}) async {
    PlayerJsCache.configureCache(Directory(cacheDirectoryPath));
    final url = CipherState.lastPlayerUrl;
    if (url != null) await PlayerJsCache.fetch(url);
    CipherState.lastPreparedAt = DateTime.now();
    return isPrepared;
  }
}

class PoTokenService {
  const PoTokenService();

  static DateTime? _lastRefreshed;

  bool get hasPoToken => _lastRefreshed != null;
  DateTime? get lastRefreshed => _lastRefreshed;
  String? getVisitorData() => InnerTubeSession.visitorData ?? InnerTubeHttp.visitorData;

  void updateInfo({required String visitorData, required String playerRequestPoToken, required String streamingPoToken}) {
    InnerTubeSession.visitorData = visitorData;
    InnerTubeHttp.visitorData = visitorData;
    _lastRefreshed = DateTime.now();
  }
}

class SessionFailureReport {
  const SessionFailureReport({this.date, this.message = 'YouTube session unavailable'});

  final DateTime? date;
  final String message;

  String toText() => message;
}

class VideoService {

  /// Most-replayed heatmap straight from the `player` response.
  Future<List<YoutiPieHeatmapMarker>> fetchMostReplayed(String videoId, {InnerTubeClient? client}) async {
    final response = await InnerTubeHttp.post(
      client ?? innerTubeClients.first,
      'player',
      {
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
      },
      headers: InnerTubeSession.headers(auth: false),
    );
    final json = response.json;
    if (json is! Map) return const [];
    return Renderers.heatmap(json);
  }
  const VideoService();

  Future<YoutiPieVideoPageResult?> fetchVideoPage({
    required String videoId,
    required RelatedVideosRequestParams relatedVideosParams,
    ExecuteDetails? details,
  }) async {
    try {
      return await YoutubeBackend.fetchVideoPage(videoId);
    } catch (_) {
      return null;
    }
  }

  Future<YoutiPieRelatedVideosResult?> fetchRelatedVideos({
    required String videoId,
    required bool userPersonalized,
    required bool preferMix,
    required RelatedVideosRequestParams relatedVideosParams,
    ExecuteDetails? details,
  }) async {
    final result = await YoutubeBackend.fetchRelatedVideos(videoId, userPersonalized);
    return result;
  }

  Future<VideoStreamsResult?> fetchVideoStreams({required String id, required InnertubeClients client, ExecuteDetails? details}) async {
    final result = await YoutubeBackend.fetchStreams(id, client);
    if (result != null && result.playability.status == VideoPlayabiltyStatus.ok) {
      unawaited(const CacheBuilder().forVideoStreams(videoId: id).write(result));
      final info = result.info;
      if (info != null) unawaited(const CacheBuilder().forStreamInfoItem(videoId: id).write(info.toStreamInfoItem()));
    }
    return result;
  }

  Future<HlsMasterPlaylist?> fetchHlsMasterPlaylist(String masterUrl) async {
    final text = await InnerTubeApi.getText(masterUrl);
    if (text == null) return null;
    final variants = <HlsVariant>[];
    final lines = const LineSplitter().convert(text);
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final bandwidth = int.tryParse(RegExp(r'BANDWIDTH=(\d+)').firstMatch(line)?.group(1) ?? '') ?? 0;
      final height = int.tryParse(RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(line)?.group(1) ?? '') ?? 0;
      // The variant uri is the first non-comment line after the tag.
      String? uri;
      for (var j = i + 1; j < lines.length; j++) {
        final next = lines[j].trim();
        if (next.isEmpty || next.startsWith('#')) continue;
        uri = next;
        break;
      }
      variants.add(HlsVariant(height: height, bandwidth: bandwidth, uri: uri));
    }
    return HlsMasterPlaylist(variants: variants, rawText: text);
  }

  Future<File?> fetchMusicVideoThumbnailToFile({required String id, required String filePath}) async {
    final bytes = await InnerTubeApi.getBytes('https://i.ytimg.com/vi/$id/maxresdefault.jpg') ??
        await InnerTubeApi.getBytes('https://i.ytimg.com/vi/$id/hqdefault.jpg');
    if (bytes == null) return null;
    final file = File(filePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<bool> changeLikeStatus({
    required YoutiPieVideoPageResult videoPage,
    required VideoEngagement? engagement,
    required LikeAction action,
  }) async {
    final endpoint = switch (action) {
      LikeAction.addLike => 'like/like',
      LikeAction.addDislike => 'like/dislike',
      LikeAction.removeLike || LikeAction.removeDislike => 'like/removelike',
    };
    final response = await InnerTubeApi.post(endpoint, {
      'target': {'videoId': videoPage.videoId},
    }, auth: true);
    return response != null;
  }
}

class PlaylistService {
  const PlaylistService();

  Future<YoutiPiePlaylistResult?> fetchPlaylist({required String playlistId, ExecuteDetails? details}) async {
    final browse = await InnerTubeApi.browse(browseId: 'VL$playlistId', auth: InnerTubeSession.isSignedIn);
    if (browse != null) {
      final items = Renderers.feedItems(browse);
      final header = findNode(browse, 'playlistHeaderRenderer') ?? findNode(browse, 'editablePlaylistDetailHeaderRenderer');
      final title = header != null ? findText(header, 'title') : findText(browse, 'title');
      final countText = header != null ? findText(header, 'videoCountText') : null;
      final description = header != null ? findText(header, 'descriptionText') ?? findText(header, 'description') : null;
      return YoutiPiePlaylistResult(
        info: HostedPlaylistInfo(
          id: playlistId,
          title: title ?? '',
          videosCount: Renderers.countFromText(countText) ?? items.length,
          videosCountText: countText ?? '${items.length}',
          description: description,
          uploader: const ChannelInfoItem(id: '', title: ''),
          thumbnails: items.isEmpty ? const [] : (items.first as StreamInfoItem).liveThumbs,
        ),
        items: items.whereType<StreamInfoItem>().toList(),
        continuation: findContinuation(browse),
      );
    }
    try {
      return await YoutubeBackend.fetchPlaylist(playlistId);
    } catch (_) {
      return null;
    }
  }

  Future<YoutiPieMixPlaylistResult?> getMixPlaylist({
    required String videoId,
    String? mixId,
    required bool includeFirstVideo,
    required bool userPersonalized,
    ExecuteDetails? details,
  }) async {
    final id = mixId ?? 'RDAMVM$videoId';
    final response = await InnerTubeApi.next(videoId: videoId, playlistId: id, auth: InnerTubeSession.isSignedIn);
    if (response == null) return null;
    final items = Renderers.playlistPanelVideos(response).where((item) => includeFirstVideo || item.id != videoId).toList();
    if (items.isEmpty) return null;
    return YoutiPieMixPlaylistResult(
      basicInfo: PlaylistInfoItem(id: id, title: items.first.title, videosCount: items.length, videosCountText: '${items.length}'),
      items: items,
      continuation: findContinuation(response),
      isPersonalized: userPersonalized,
    );
  }

  Future<bool> addRemoveVideosInPlaylist({
    required Iterable<String>? videosToAdd,
    required Iterable<String>? videosToRemove,
    required String playlistId,
    required Rxn<YoutiPieUserPlaylistsResult>? mainList,
    required void Function(PlaylistInfoItemUser) onUserPlaylistUpdated,
  }) async {
    final actions = <Map<String, Object?>>[
      for (final id in videosToAdd ?? const <String>[]) {'action': 'ACTION_ADD_VIDEO', 'addedVideoId': id},
      for (final id in videosToRemove ?? const <String>[]) {'action': 'ACTION_REMOVE_VIDEO', 'removedVideoId': id},
    ];
    if (actions.isEmpty) return true;
    final response = await InnerTubeApi.post('browse/edit_playlist', {
      'playlistId': playlistId,
      'actions': actions,
    }, auth: true);
    if (response == null) return false;
    final status = findText(response, 'status');
    if (status != null && status.toLowerCase().contains('fail')) return false;
    final list = mainList?.value;
    if (list != null) {
      final existing = firstWhereOrNull(list.items, (item) => item.id == playlistId);
      if (existing != null) {
        final delta = (videosToAdd?.length ?? 0) - (videosToRemove?.length ?? 0);
        onUserPlaylistUpdated(
          PlaylistInfoItemUser(
            id: existing.id,
            title: existing.title,
            videosCount: (existing.videosCount ?? 0) + delta,
            videosCountText: '${(existing.videosCount ?? 0) + delta}',
            thumbnails: existing.thumbnails,
            privacy: existing.privacy,
          ),
        );
      }
    }
    return true;
  }
}

class YoutiPiePlaylistEditCallbacks {
  const YoutiPiePlaylistEditCallbacks({required this.oldPlaylist, required this.newPlaylistCallback});

  final YoutiPiePlaylistResultBase Function() oldPlaylist;
  final void Function(YoutiPiePlaylistResultBase) newPlaylistCallback;
}

class UserPlaylistService {
  const UserPlaylistService();

  // These limits are used by the existing playlist text fields.
  int get MAX_PLAYLIST_NAME => 150;
  int get MAX_PLAYLIST_DESCRIPTION => 5000;

  Future<YoutiPieUserPlaylistsResult?> getUserPlaylists({ExecuteDetails? details}) async {
    final response = await InnerTubeApi.browse(browseId: 'FEplaylist_aggregation', auth: true);
    if (response == null) return null;
    return injectDefaultPlaylistsInUserPlaylists(
      YoutiPieUserPlaylistsResult(items: Renderers.userPlaylists(response), continuation: findContinuation(response)),
    );
  }

  Future<List<PlaylistForVideoItem>?> getPlaylistsForVideo({required String videoId, required bool insertActiveAtTop}) async {
    final response = await InnerTubeApi.post('playlist/get_add_to_playlist', {'videoId': videoId}, auth: true);
    if (response == null) return null;
    final items = <PlaylistForVideoItem>[];
    for (final node in walkJson(response)) {
      final renderer = node['playlistAddToOptionRenderer'];
      if (renderer is! Map) continue;
      final id = renderer['playlistId'] as String?;
      if (id == null || id.isEmpty) continue;
      final privacyText = renderer['privacy'] as String? ?? '';
      items.add(
        PlaylistForVideoItem(
          playlistId: id,
          playlistTitle: textOf(renderer['title']),
          privacy: privacyText.contains('Private')
              ? PlaylistPrivacy.private
              : privacyText.contains('Unlisted')
                  ? PlaylistPrivacy.unlisted
                  : privacyText.contains('Public')
                      ? PlaylistPrivacy.public
                      : null,
          containsVideo: (renderer['containsSelectedVideos'] as String?) != 'NONE',
        ),
      );
    }
    if (insertActiveAtTop) items.sort((a, b) => (b.containsVideo ?? false) ? 1 : -1);
    return items;
  }

  Future<YoutiPieUserPlaylistsResult> injectDefaultPlaylistsInUserPlaylists(YoutiPieUserPlaylistsResult result) async {
    final items = [...result.items];
    bool has(String id) => items.any((item) => item.id == id);
    if (!has('WL')) {
      items.insert(0, const PlaylistInfoItemUser(id: 'WL', title: 'Watch later', privacy: PlaylistPrivacy.private));
    }
    if (!has('LL')) {
      items.insert(1, const PlaylistInfoItemUser(id: 'LL', title: 'Liked videos', privacy: PlaylistPrivacy.private));
    }
    return YoutiPieUserPlaylistsResult(items: items, continuation: result.continuation);
  }

  Future<({String title, String? description, PlaylistPrivacy? privacy})?> getPlaylistEditInfo(String playlistId) async {
    final response = await InnerTubeApi.browse(browseId: 'VL$playlistId', auth: true);
    if (response == null) return null;
    final header = findNode(response, 'playlistHeaderRenderer') ?? findNode(response, 'editablePlaylistDetailHeaderRenderer');
    final title = header != null ? findText(header, 'title') : findText(response, 'title');
    if (title == null) return null;
    final description = header != null ? findText(header, 'descriptionText') ?? findText(header, 'description') : null;
    final privacyText = header != null ? findText(header, 'privacy') : null;
    return (
      title: title,
      description: description,
      privacy: privacyText == null
          ? null
          : privacyText.toLowerCase().contains('private')
              ? PlaylistPrivacy.private
              : privacyText.toLowerCase().contains('unlisted')
                  ? PlaylistPrivacy.unlisted
                  : PlaylistPrivacy.public,
    );
  }

  String? validatePlaylistTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return 'Title cannot be empty';
    if (trimmed.length > MAX_PLAYLIST_NAME) return 'Title cannot exceed $MAX_PLAYLIST_NAME characters';
    return null;
  }

  Future<String?> createPlaylist({
    required Rxn<YoutiPieUserPlaylistsResult>? mainList,
    required String title,
    required Iterable<String> initialVideoIds,
    required PlaylistPrivacy? privacy,
  }) async {
    final response = await InnerTubeApi.post('playlist/create', {
      'title': title,
      'privacyStatus': _privacyName(privacy),
      'videoIds': initialVideoIds.toList(),
    }, auth: true);
    if (response == null) return null;
    final playlistId = findText(response, 'playlistId');
    final list = mainList?.value;
    if (playlistId != null && list != null) {
      list.items.insert(
        0,
        PlaylistInfoItemUser(
          id: playlistId,
          title: title,
          videosCount: initialVideoIds.length,
          videosCountText: '${initialVideoIds.length}',
          privacy: privacy,
        ),
      );
    }
    return playlistId;
  }

  Future<bool> editPlaylist({
    required Rxn<YoutiPieUserPlaylistsResult>? mainList,
    required List<YoutiPiePlaylistEditCallbacks> playlists,
    required String playlistId,
    required String title,
    required String? description,
    required PlaylistPrivacy? privacy,
    required bool? newVideosAtTop,
  }) async {
    final actions = <Map<String, Object?>>[
      {'action': 'ACTION_SET_PLAYLIST_NAME', 'playlistName': title},
      if (description != null) {'action': 'ACTION_SET_PLAYLIST_DESCRIPTION', 'playlistDescription': description},
      if (privacy != null) {'action': 'ACTION_SET_PLAYLIST_PRIVACY', 'playlistPrivacy': _privacyName(privacy)},
      if (newVideosAtTop != null)
        {'action': 'ACTION_SET_PLAYLIST_ORDER', 'playlistOrder': newVideosAtTop ? 'PLAYLIST_ORDER_NEWEST_FIRST' : 'PLAYLIST_ORDER_OLDEST_FIRST'},
    ];
    final response = await InnerTubeApi.post('browse/edit_playlist', {
      'playlistId': playlistId,
      'actions': actions,
    }, auth: true);
    if (response == null) return false;
    final list = mainList?.value;
    if (list != null) {
      final index = list.items.indexWhere((item) => item.id == playlistId);
      if (index >= 0) {
        final existing = list.items[index];
        list.items[index] = PlaylistInfoItemUser(
          id: existing.id,
          title: title,
          videosCount: existing.videosCount,
          videosCountText: existing.videosCountText,
          thumbnails: existing.thumbnails,
          privacy: privacy ?? existing.privacy,
        );
      }
    }
    return true;
  }

  Future<bool> removeHostedPlaylistFromLibrary({required YoutiPiePlaylistResult playlist}) async {
    final response = await InnerTubeApi.post('browse/edit_playlist', {
      'playlistId': playlist.info.id,
      'actions': [
        {'action': 'ACTION_REMOVE_PLAYLIST'},
      ],
    }, auth: true);
    return response != null;
  }

  Future<bool> addHostedPlaylistToLibrary({required YoutiPiePlaylistResult playlist}) async {
    final response = await InnerTubeApi.post('browse/edit_playlist', {
      'playlistId': playlist.info.id,
      'actions': [
        {'action': 'ACTION_ADD_PLAYLIST'},
      ],
    }, auth: true);
    return response != null;
  }

  static String _privacyName(PlaylistPrivacy? privacy) => switch (privacy) {
        PlaylistPrivacy.private => 'PRIVATE',
        PlaylistPrivacy.unlisted => 'UNLISTED',
        PlaylistPrivacy.public || null => 'PUBLIC',
      };
}

class ChannelService {
  const ChannelService();

  Future<YoutiPieChannelPageResult?> fetchChannelPage({required String? channelId, String? handle, ExecuteDetails? details}) async {
    final browseId = channelId ?? (handle == null ? null : (handle.startsWith('@') ? handle : '@$handle'));
    if (browseId == null || browseId.isEmpty) return null;
    final response = await InnerTubeApi.browse(browseId: browseId, auth: InnerTubeSession.isSignedIn);
    if (response == null) return null;
    final info = ChannelRenderers.info(response);
    return YoutiPieChannelPageResult(
      id: info.id.isNotEmpty ? info.id : browseId,
      title: info.title ?? '',
      subscribersCount: info.subscribersCount,
      subscribersCountText: info.subscribersCountText,
      thumbnails: info.thumbnails,
      banners: Renderers.thumbnails(findNode(response, 'banner')),
      tabs: const [ChannelTab.videos, ChannelTab.shorts, ChannelTab.playlists],
    );
  }

  Future<ChannelPageAbout?> fetchChannelAbout({required YoutiPieChannelPageResult channel, ExecuteDetails? details}) async {
    final response = await InnerTubeApi.browse(browseId: channel.id, auth: InnerTubeSession.isSignedIn);
    if (response == null) return null;
    final about = findNode(response, 'aboutChannelViewModel');
    final viewCount = about != null ? findText(about, 'viewCountText') : null;
    return ChannelPageAbout(
      description: about != null ? findText(about, 'description') : null,
      subscriberCount: null,
      subscriberCountText: about != null ? findText(about, 'subscriberCountText') : null,
      videoCount: null,
      videoCountText: about != null ? findText(about, 'videoCountText') : null,
      viewCount: Renderers.countFromText(viewCount),
      viewCountText: viewCount,
      joinedText: about != null ? findText(about, 'joinedDateText') : null,
      country: about != null ? findText(about, 'country') : null,
    );
  }

  Future<YoutiPieChannelTabResult?> fetchChannelTab({
    required String channelId,
    required ChannelTab tab,
    YoutiPieItemsSort? sort,
    ExecuteDetails? details,
  }) async {
    final params = _tabParams(tab);
    final response = await InnerTubeApi.browse(browseId: channelId, params: params, auth: InnerTubeSession.isSignedIn);
    if (response == null) return null;
    return YoutiPieChannelTabResult(
      channelId: channelId,
      items: Renderers.feedItems(response),
      continuation: findContinuation(response),
    );
  }

  static String? _tabParams(ChannelTab tab) => switch (tab) {
        ChannelTab.videos => 'EgZ2aWRlb3PyBgQKAjoA',
        ChannelTab.shorts => 'EgZzaG9ydHPyBgUKA5oBAA%3D%3D',
        ChannelTab.playlists => 'EglwbGF5bGlzdHPyBgQKAjAB',
        _ => null,
      };

  Future<({bool isNowSubbed, ChannelNotifications? newNotificationStatus})?> changeSubscribeStatus({
    required YoutiPieChannelInfo? mainChannelInfo,
    required ChannelEngagement? channelEngagement,
    required bool subscribe,
  }) async {
    final channelId = mainChannelInfo?.id;
    if (channelId == null || channelId.isEmpty) return null;
    final response = await InnerTubeApi.post(
      subscribe ? 'subscription/subscribe' : 'subscription/unsubscribe',
      {
        'channelIds': [channelId],
      },
      auth: true,
    );
    if (response == null) return null;
    final subscribed = findNode(response, 'subscribeButtonRenderer')?['subscribed'];
    return (isNowSubbed: subscribed is bool ? subscribed : subscribe, newNotificationStatus: null);
  }

  Future<bool> changeChannelNotificationStatus({
    required YoutiPieChannelInfo? mainChannelInfo,
    required ChannelNotifications notifications,
  }) async {
    final channelId = mainChannelInfo?.id;
    if (channelId == null || channelId.isEmpty) return false;
    final response = await InnerTubeApi.browse(browseId: channelId, auth: true);
    if (response == null) return false;
    String? params;
    for (final node in walkJson(response)) {
      final endpoint = node['modifyChannelNotificationPreferenceEndpoint'];
      if (endpoint is! Map) continue;
      final candidate = endpoint['params'] as String?;
      final value = endpoint['notificationPreference'] as String? ?? '';
      if (candidate == null) continue;
      final matches = switch (notifications) {
        ChannelNotifications.all => value.contains('ALL'),
        ChannelNotifications.personalized => value.contains('PERSONALIZED'),
        ChannelNotifications.none => value.contains('NONE'),
      };
      if (matches) {
        params = candidate;
        break;
      }
      params ??= candidate;
    }
    if (params == null) return false;
    final result = await InnerTubeApi.post('notification/modify_channel_preference', {
      'channelId': channelId,
      'params': params,
    }, auth: true);
    return result != null;
  }
}

class UserChannelService {
  const UserChannelService();

  Future<YoutiPieUserChannelsResult?> fetchUserChannels({ExecuteDetails? details}) async {
    final response = await InnerTubeApi.browse(browseId: 'FEchannels', auth: true);
    if (response == null) return null;
    final channels = Renderers.feedItems(response).whereType<ChannelInfoItem>().toList();
    return YoutiPieUserChannelsResult(
      items: channels
          .map((channel) => YoutiPieChannelInfo(id: channel.id, title: channel.title, handler: channel.handler, thumbnails: channel.thumbnails))
          .toList(),
      continuation: findContinuation(response),
    );
  }

  Future<YoutiPieUserChannelsAllVideosResult?> fetchUserChannelsAllVideos({ExecuteDetails? details}) async {
    final response = await InnerTubeApi.browse(browseId: 'FEchannels', auth: true);
    if (response == null) return null;
    final videos = Renderers.feedItems(response).whereType<StreamInfoItem>().toList();
    if (videos.isEmpty) {
      final feed = await InnerTubeApi.browse(browseId: 'FEsubscriptions', auth: true);
      return YoutiPieUserChannelsAllVideosResult(
        items: feed == null ? const [] : Renderers.feedItems(feed).whereType<StreamInfoItem>().toList(),
        continuation: feed == null ? null : findContinuation(feed),
      );
    }
    return YoutiPieUserChannelsAllVideosResult(items: videos, continuation: findContinuation(response));
  }
}

class CommentService {
  const CommentService();

  Future<YoutiPieCommentResult?> fetchComments({required String videoId, required String continuationToken, ExecuteDetails? details}) async {
    Map<String, dynamic>? response;
    if (continuationToken.isEmpty) {
      final watch = await InnerTubeApi.next(videoId: videoId, auth: InnerTubeSession.isSignedIn);
      if (watch == null) return null;
      final token = _commentsSectionToken(watch);
      if (token == null) {
        return YoutiPieCommentResult(videoId: videoId, items: const [], commentsCount: 0);
      }
      response = await InnerTubeApi.next(continuation: token, auth: InnerTubeSession.isSignedIn);
    } else {
      response = await InnerTubeApi.next(continuation: continuationToken, auth: InnerTubeSession.isSignedIn);
    }
    if (response == null) return null;
    return _commentResult(videoId, response);
  }

  static YoutiPieCommentResult _commentResult(String videoId, Map<String, dynamic> response) {
    final parsed = Renderers.comments(response);
    final token = parsed.continuation;
    return YoutiPieCommentResult(
      videoId: videoId,
      items: parsed.items,
      continuation: token,
      commentsCount: parsed.commentsCount,
      createParams: parsed.createParams,
      sorters: parsed.sorters,
      paging: token == null ? null : PagingState(token),
      nextPage: token == null
          ? null
          : (details) async {
              final next = await InnerTubeApi.next(continuation: token, auth: InnerTubeSession.isSignedIn);
              if (next == null) return YoutiPieCommentResult(videoId: videoId, items: const []);
              return _commentResult(videoId, next);
            },
    );
  }

  /// The comments tab hides behind its own continuation inside `next`.
  static String? _commentsSectionToken(Map<String, dynamic> watch) {
    for (final node in walkJson(watch)) {
      final section = node['itemSectionRenderer'];
      if (section is! Map || section['sectionIdentifier'] != 'comment-item-section') continue;
      final token = findContinuation(section);
      if (token != null) return token;
    }
    return null;
  }

  Future<YoutiPieNotificationCommentResult?> fetchNotificationComments({
    required String videoId,
    required String linkedCommentId,
    ExecuteDetails? details,
  }) async {
    final comments = await fetchComments(videoId: videoId, continuationToken: '');
    if (comments == null) return null;
    final match = comments.items.where((item) => item.commentId == linkedCommentId).toList();
    return YoutiPieNotificationCommentResult(
      items: match.isEmpty ? comments.items : match,
      continuation: comments.continuation,
    );
  }

  Future<YoutiPieCommentReplyResult?> fetchCommentReplies({required CommentInfoItem mainComment, ExecuteDetails? details}) async {
    final token = mainComment.replyContinuation;
    if (token == null || token.isEmpty) return YoutiPieCommentReplyResult(commentId: mainComment.commentId, items: const []);
    final response = await InnerTubeApi.next(continuation: token, auth: InnerTubeSession.isSignedIn);
    if (response == null) return null;
    final parsed = Renderers.commentReplies(response);
    return YoutiPieCommentReplyResult(
      commentId: mainComment.commentId,
      items: parsed.items,
      continuation: parsed.continuation,
    );
  }

  Future<bool> changeLikeStatus({
    required CommentInfoItemBase comment,
    required YoutiPieListWrapper<CommentInfoItemBase> mainList,
    required LikeAction action,
  }) async {
    final actionName = switch (action) {
      LikeAction.addLike => 'ACTION_LIKE',
      LikeAction.removeLike => 'ACTION_UNLIKE',
      LikeAction.addDislike => 'ACTION_DISLIKE',
      LikeAction.removeDislike => 'ACTION_UNDISLIKE',
    };
    final response = await InnerTubeApi.post('comment/perform_comment_action', {
      'commentId': comment.commentId,
      'actions': [actionName],
    }, auth: true);
    return response != null;
  }

  Future<CommentInfoItem?> createComment({
    required YoutiPieCommentResult? mainList,
    required String? createCommentParams,
    required String content,
    required YoutiPieVideoPageResult? videoPage,
    required String videoId,
  }) async {
    var params = createCommentParams;
    if (params == null || params.isEmpty) {
      final watch = await InnerTubeApi.next(videoId: videoId, auth: true);
      params = watch == null ? null : Renderers.commentCreateParams(watch);
    }
    if (params == null) return null;
    final response = await InnerTubeApi.post('comment/create_comment', {
      'createCommentParams': params,
      'commentText': content,
    }, auth: true);
    if (response == null) return null;
    final created = Renderers.comments(response).items;
    return created.isEmpty ? null : created.first;
  }

  Future<CommentInfoItem?> editComment({
    required YoutiPieCommentResult? mainList,
    required CommentInfoItem comment,
    required String content,
  }) async {
    final response = await InnerTubeApi.post('comment/update_comment', {
      'commentId': comment.commentId,
      'commentText': content,
    }, auth: true);
    if (response == null) return null;
    final updated = Renderers.comments(response).items;
    return updated.isEmpty ? null : updated.first;
  }

  Future<bool> deleteComment({
    required YoutiPieCommentResult? mainList,
    required CommentInfoItem comment,
    required YoutiPieVideoPageResult? videoPage,
  }) async {
    final response = await InnerTubeApi.post('comment/perform_comment_action', {
      'commentId': comment.commentId,
      'actions': ['ACTION_DELETE'],
    }, auth: true);
    return response != null;
  }

  Future<CommentInfoItemBase?> createReply({
    required YoutiPieCommentReplyResult? mainList,
    required String? createReplyParams,
    required String content,
    required CommentInfoItem? mainComment,
    required YoutiPieCommentResult? commentsList,
    required YoutiPieVideoPageResult? videoPage,
    required String videoId,
  }) async {
    var params = createReplyParams ?? mainComment?.replyContinuation;
    if (params == null || params.isEmpty) {
      final watch = await InnerTubeApi.next(videoId: videoId, auth: true);
      params = watch == null ? null : Renderers.commentCreateParams(watch);
    }
    if (params == null) return null;
    final response = await InnerTubeApi.post('comment/create_comment_reply', {
      'createReplyParams': params,
      'commentText': content,
    }, auth: true);
    if (response == null) return null;
    final created = Renderers.commentReplies(response).items;
    return created.isEmpty ? null : created.first;
  }

  Future<CommentInfoItemBase?> editReply({
    required YoutiPieCommentReplyResult? mainList,
    required CommentInfoItemBase reply,
    required String content,
    required String videoId,
  }) async {
    final response = await InnerTubeApi.post('comment/update_comment', {
      'commentId': reply.commentId,
      'commentText': content,
    }, auth: true);
    if (response == null) return null;
    final updated = Renderers.commentReplies(response).items;
    return updated.isEmpty ? null : updated.first;
  }

  Future<bool> deleteReply({
    required YoutiPieCommentReplyResult? mainList,
    required CommentInfoItemBase reply,
    required CommentInfoItem mainComment,
    required YoutiPieCommentResult? commentsList,
    required YoutiPieVideoPageResult? videoPage,
  }) async {
    final response = await InnerTubeApi.post('comment/perform_comment_action', {
      'commentId': reply.commentId,
      'actions': ['ACTION_DELETE'],
    }, auth: true);
    return response != null;
  }
}

class FeedService {
  const FeedService();

  Future<YoutiPieFeedResult?> fetchFeed({ExecuteDetails? details}) async {
    final response = await InnerTubeApi.browse(browseId: 'FEwhat_to_watch', auth: InnerTubeSession.isSignedIn);
    if (response == null) {
      try {
        return await YoutubeBackend.fetchFeed();
      } catch (_) {
        return null;
      }
    }
    _feedbackTokens.addAll(Renderers.feedbackTokens(response));
    return _feedResult(response);
  }

  static YoutiPieFeedResult _feedResult(Map<String, dynamic> response) {
    final token = findContinuation(response);
    return YoutiPieFeedResult(
      items: Renderers.feedItems(response),
      continuation: token,
      paging: token == null ? null : PagingState(token),
      nextPage: token == null
          ? null
          : (details) async {
              final next = await InnerTubeApi.browse(continuation: token, auth: InnerTubeSession.isSignedIn);
              return next == null ? const YoutiPieFeedResult(items: []) : _feedResult(next);
            },
    );
  }

  Future<YoutiPieNotificationResult?> fetchNotifications({ExecuteDetails? details, required bool useNewExtractor}) async {
    final response = await InnerTubeApi.browse(browseId: 'FEnotifications_inbox', auth: true);
    if (response == null) return null;
    _notificationFeedback.addAll(Renderers.notificationFeedbackTokens(response));
    return _notificationResult(response);
  }

  static YoutiPieNotificationResult _notificationResult(Map<String, dynamic> response) {
    final token = findContinuation(response);
    return YoutiPieNotificationResult(
      items: Renderers.notifications(response),
      continuation: token,
      paging: token == null ? null : PagingState(token),
      nextPage: token == null
          ? null
          : (details) async {
              final next = await InnerTubeApi.browse(continuation: token, auth: true);
              return next == null ? const YoutiPieNotificationResult(items: []) : _notificationResult(next);
            },
    );
  }
}

/// Feedback tokens for notifications, keyed by notification id.
final Map<String, String> _notificationFeedback = {};

class NotificationService {
  const NotificationService();

  Future<bool> markNotficationRead({required YoutiPieNotificationResult mainList, required StreamInfoItemNotification notification}) async {
    final response = await InnerTubeApi.post('notification/record_notification_as_read', {
      'notificationIds': [notification.notificationId],
    }, auth: true);
    return response != null;
  }

  Future<bool> applyMenuAction({
    required YoutiPieNotificationResult mainList,
    required StreamInfoItemNotification notification,
    required NotificationMenuAction action,
  }) async {
    var token = _notificationFeedback[notification.notificationId];
    if (token == null) {
      final refreshed = await InnerTubeApi.browse(browseId: 'FEnotifications_inbox', auth: true);
      if (refreshed == null) return false;
      _notificationFeedback.addAll(Renderers.notificationFeedbackTokens(refreshed));
      token = _notificationFeedback[notification.notificationId];
    }
    if (token == null) return false;
    final response = await InnerTubeApi.post('feedback', {
      'feedbackTokens': [token],
    }, auth: true);
    return response != null;
  }
}

class FeedbackService {
  const FeedbackService();

  Future<YoutiPieFeedbackUndo?> sendFeedback({
    required YoutiPieFeedbackHolder list,
    required MapSerializable item,
    required FeedbackMenuAction action,
  }) async {
    final key = item.cacheKey;
    final token = (key == null ? null : _feedbackTokens[key]) ?? action.undoToken;
    if (token == null) return null;
    final response = await InnerTubeApi.post('feedback', {
      'feedbackTokens': [token],
    }, auth: true);
    if (response == null) return null;
    final undoToken = findText(response, 'feedbackToken');
    return YoutiPieFeedbackUndo(undoToken: undoToken);
  }

  Future<bool> undoFeedback(YoutiPieFeedbackUndo undo) async {
    final token = undo.undoToken;
    if (token == null) return false;
    final response = await InnerTubeApi.post('feedback', {
      'feedbackTokens': [token],
    }, auth: true);
    return response != null;
  }
}

class SearchService {
  const SearchService();

  Future<List<SearchSuggestionInfo>?> getSuggestions(String query, {ExecuteDetails? details}) async {
    try {
      return await YoutubeBackend.getSuggestions(query);
    } catch (_) {
      return const [];
    }
  }

  Future<YoutiPieSearchResult?> search(
    String query, {
    required YoutiPieSearchFilters filters,
    required bool peopleAlsoWatched,
    ExecuteDetails? details,
  }) async {
    final params = _filterParams(filters);
    final response = await InnerTubeApi.search(query, params: params, auth: InnerTubeSession.isSignedIn);
    if (response == null) {
      try {
        return await YoutubeBackend.search(query, filters);
      } catch (_) {
        return null;
      }
    }
    final items = Renderers.feedItems(response);
    _feedbackTokens.addAll(Renderers.feedbackTokens(response));
    final sections = <YoutiPieHistoryChunk>[];
    for (final node in walkJson(response)) {
      final section = node['itemSectionRenderer'];
      if (section is! Map) continue;
      final title = findText(section, 'title');
      final sectionItems = Renderers.feedItems(section);
      if (sectionItems.isEmpty) continue;
      sections.add(YoutiPieHistoryChunk(title: title ?? '', items: sectionItems));
    }
    return YoutiPieSearchResult(
      items: sections.isEmpty ? [YoutiPieHistoryChunk(title: 'Results', items: items)] : sections,
      continuation: findContinuation(response),
    );
  }

  static String? _filterParams(YoutiPieSearchFilters filters) {
    if (filters.type == YoutiPieSearchType.all) return null;
    return switch (filters.type) {
      YoutiPieSearchType.video => 'EgIQAQ%3D%3D',
      YoutiPieSearchType.channel => 'EgIQAg%3D%3D',
      YoutiPieSearchType.playlist => 'EgIQAw%3D%3D',
      YoutiPieSearchType.movie => 'EgIQBA%3D%3D',
      YoutiPieSearchType.all => null,
    };
  }
}

class HashtagService {
  const HashtagService();

  Future<YoutiPieHashtagResult?> fetchHashtag({required String params, ExecuteDetails? details}) async {
    var response = await InnerTubeApi.browse(browseId: 'FEhashtag', params: params, auth: InnerTubeSession.isSignedIn);
    if (response == null) {
      final tag = _tagFromParams(params);
      if (tag == null) return null;
      response = await InnerTubeApi.search('#$tag', auth: InnerTubeSession.isSignedIn);
    }
    if (response == null) return null;
    final items = Renderers.feedItems(response);
    _feedbackTokens.addAll(Renderers.feedbackTokens(response));
    return YoutiPieHashtagResult(items: items, continuation: findContinuation(response));
  }

  static String? _tagFromParams(String params) {
    try {
      var normalized = params.replaceAll('-', '+').replaceAll('_', '/');
      normalized = normalized.padRight(normalized.length + (4 - normalized.length % 4) % 4, '=');
      final decoded = utf8.decode(base64Decode(normalized), allowMalformed: true).trim();
      final cleaned = decoded.replaceAll('#', '').trim();
      return cleaned.isEmpty ? null : cleaned;
    } catch (_) {
      return params.isEmpty ? null : params;
    }
  }
}

class HistoryService {
  const HistoryService();

  Future<YoutiPieHistoryResult?> fetchHistory({ExecuteDetails? details}) async {
    final response = await InnerTubeApi.browse(browseId: 'FEhistory', auth: true);
    if (response == null) return null;
    final chunks = <YoutiPieHistoryChunk>[];
    for (final node in walkJson(response)) {
      final section = node['itemSectionRenderer'];
      if (section is! Map) continue;
      final items = Renderers.feedItems(section);
      if (items.isEmpty) continue;
      chunks.add(YoutiPieHistoryChunk(title: findText(section, 'title') ?? '', items: items));
    }
    if (chunks.isEmpty) {
      final items = Renderers.feedItems(response);
      if (items.isNotEmpty) chunks.add(YoutiPieHistoryChunk(title: '', items: items));
    }
    _feedbackTokens.addAll(Renderers.feedbackTokens(response));
    final token = findContinuation(response);
    return YoutiPieHistoryResult(
      items: chunks,
      continuation: token,
      paging: token == null ? null : PagingState(token),
      nextPage: token == null
          ? null
          : (details) async {
              final next = await InnerTubeApi.browse(continuation: token, auth: true);
              if (next == null) return const YoutiPieHistoryResult(items: []);
              final nextChunks = <YoutiPieHistoryChunk>[];
              for (final node in walkJson(next)) {
                final section = node['itemSectionRenderer'];
                if (section is! Map) continue;
                final items = Renderers.feedItems(section);
                if (items.isEmpty) continue;
                nextChunks.add(YoutiPieHistoryChunk(title: findText(section, 'title') ?? '', items: items));
              }
              final nextToken = findContinuation(next);
              return YoutiPieHistoryResult(
                items: nextChunks,
                continuation: nextToken,
                paging: nextToken == null ? null : PagingState(nextToken),
                nextPage: null,
              );
            },
    );
  }

  Future<(bool,)> addVideoToHistory({required String? statsPlaybackUrl, required String? statsWatchtimeUrl}) async {
    var success = false;
    for (final url in [statsPlaybackUrl, statsWatchtimeUrl]) {
      if (url == null || url.isEmpty) continue;
      final body = await InnerTubeApi.postUrlEncoded(url, {});
      if (body != null) success = true;
    }
    return (success,);
  }
}

class MusicService {
  const MusicService();

  Future<YoutiPieMusicBrowseResult?> browse(YoutiPieMusicBrowseEndpoint endpoint, {ExecuteDetails? details}) async {
    final params = endpoint.formValues.isEmpty ? null : endpoint.formValues.last;
    final response = await InnerTubeApi.browse(
      browseId: endpoint.browseId,
      params: params,
      client: InnerTubeApi.musicClient,
      auth: InnerTubeSession.isSignedIn,
    );
    if (response == null) return null;
    final header = findNode(response, 'musicResponsiveHeaderRenderer') ?? findNode(response, 'musicDetailHeaderRenderer');
    return YoutiPieMusicBrowseResult(
      items: Renderers.musicShelves(response),
      chips: Renderers.musicChips(response),
      formOptions: Renderers.musicFormOptions(response),
      title: header != null ? findText(header, 'title') ?? '' : findText(response, 'title') ?? '',
      subtitle: header != null ? findText(header, 'subtitle') : null,
      channelId: null,
      avatarThumbnails: header != null ? Renderers.thumbnails(findNode(header, 'thumbnail')) : const [],
      continuation: findContinuation(response),
    );
  }

  Future<YoutiPieMusicSearchResult?> search(String query, {String? params, ExecuteDetails? details}) async {
    final response = await InnerTubeApi.search(
      query,
      params: params,
      client: InnerTubeApi.musicClient,
      auth: InnerTubeSession.isSignedIn,
    );
    if (response == null) return null;
    final items = <YoutubeFeed>[];
    YoutiPieMusicTopResult? topResult;
    for (final node in walkJson(response)) {
      final card = node['musicCardShelfRenderer'];
      if (card is Map && topResult == null) {
        final topItems = Renderers.feedItems(card);
        if (topItems.isNotEmpty) {
          topResult = YoutiPieMusicTopResult(
            item: topItems.first,
            subtitle: findText(card, 'subtitle') ?? '',
            items: topItems.skip(1).toList(),
          );
          continue;
        }
      }
      final item = Renderers.feedItem(node);
      if (item != null) items.add(item);
    }
    final seen = <String>{};
    return YoutiPieMusicSearchResult(
      query: query,
      items: items.where((item) => seen.add(item.cacheKey ?? '')).toList(),
      chips: Renderers.musicSearchChips(response),
      topResult: topResult,
      continuation: findContinuation(response),
    );
  }
}

class SponsorBlockService {
  const SponsorBlockService();

  static const _defaultServer = 'https://sponsor.ajay.app';

  Future<SponsorBlockSegmentsResult?> getSegments(
    String videoId, {
    required List<String> categories,
    required String? serverAddress,
    ExecuteDetails? details,
  }) async {
    final server = (serverAddress == null || serverAddress.isEmpty) ? _defaultServer : serverAddress;
    final url = '$server/api/skipSegments?videoID=$videoId&categories=${Uri.encodeComponent(jsonEncode(categories))}';
    final response = await InnerTubeApi.getJson(url);
    if (response == null) {
      final list = await InnerTubeApi.getJsonList(url);
      if (list == null) return SponsorBlockSegmentsResult();
      return SponsorBlockSegmentsResult(segments: _parseSegments(list));
    }
    final raw = response['segments'];
    return SponsorBlockSegmentsResult(segments: raw is List ? _parseSegments(raw) : const []);
  }

  static List<SponsorBlockSegment> _parseSegments(List raw) {
    final segments = <SponsorBlockSegment>[];
    for (final entry in raw) {
      if (entry is! Map) continue;
      final range = entry['segment'];
      if (range is! List || range.length < 2) continue;
      segments.add(
        SponsorBlockSegment(
          category: entry['category'] as String? ?? '',
          uuid: entry['UUID'] as String? ?? entry['uuid'] as String? ?? '',
          segmentStartMS: ((range[0] as num) * 1000).round(),
          segmentEndMS: ((range[1] as num) * 1000).round(),
          actionType: entry['actionType'] as String? ?? 'skip',
        ),
      );
    }
    return segments;
  }

  Future<void> trackSkippedSegment(String uuid, {required String? serverAddress}) async {
    if (uuid.isEmpty) return;
    final server = (serverAddress == null || serverAddress.isEmpty) ? _defaultServer : serverAddress;
    await InnerTubeApi.postJson('$server/api/skipSegments/$uuid/vote', {'vote': 1});
  }
}

extension type DislikeVoteRequest(Future<void> _future) implements Future<void> {
  Future<void> ignoreError() => _future.onError((_, _) {});
}

class DislikeService {
  const DislikeService();

  static final String _userId = _randomUserId();

  static String _randomUserId() {
    final random = Random();
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }

  Future<({int? dislikes})?> fetchDislikes(String videoId) async {
    final response = await InnerTubeApi.getJson('https://returnyoutubedislikeapi.com/votes?videoId=$videoId');
    if (response == null) return null;
    final dislikes = response['dislikes'];
    return (dislikes: dislikes is num ? dislikes.toInt() : null);
  }

  DislikeVoteRequest sendVoteAction(String videoId, LikeAction action) {
    final value = switch (action) {
      LikeAction.addLike => 1,
      LikeAction.addDislike => -1,
      LikeAction.removeLike || LikeAction.removeDislike => 0,
    };
    return DislikeVoteRequest(
      InnerTubeApi.postJson('https://returnyoutubedislikeapi.com/interactions/vote', {
        'userId': _userId,
        'videoId': videoId,
        'value': value,
      }),
    );
  }
}

class MissingInfoService {
  const MissingInfoService();

  Future<MissingVideoInfo?> fetchMissingInfo({required String videoId}) async {
    final oembed = await InnerTubeApi.getJson(
      'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$videoId&format=json',
    );
    if (oembed != null) {
      return MissingVideoInfo(
        videoId: videoId,
        title: oembed['title'] as String?,
        channelName: oembed['author_name'] as String?,
        sources: [Uri.parse('https://www.youtube.com/watch?v=$videoId')],
        subsource: 'oembed',
      );
    }
    final page = await YoutubeBackend.fetchVideoPage(videoId);
    if (page.videoInfo != null) {
      return MissingVideoInfo(
        videoId: videoId,
        title: page.videoInfo!.title,
        channelName: page.channelInfo?.title,
        channelId: page.channelInfo?.id,
        videoPage: page,
        sources: [Uri.parse('https://www.youtube.com/watch?v=$videoId')],
        subsource: 'innertube',
      );
    }
    return null;
  }

  Future<Uint8List?> fetchMissingThumbnail({required String videoId}) async {
    final bytes = await InnerTubeApi.getBytes('https://i.ytimg.com/vi/$videoId/hqdefault.jpg');
    return bytes == null ? null : Uint8List.fromList(bytes);
  }
}
