import '../../class/channels/channel_info.dart';
import '../../class/comments/comment_info_item.dart';
import '../../class/comments/comment_info_item_base.dart';
import '../../class/music/music_chip.dart';
import '../../class/music/music_browse_endpoint.dart';
import '../../class/music/music_form_option.dart';
import '../../class/music/music_search_chip.dart';
import '../../class/music/music_shelf.dart';
import '../../class/notification_menu_action.dart';
import '../../class/stream_info_item/stream_info_item.dart';
import '../../class/stream_info_item/stream_info_item_notification.dart';
import '../../class/thumbnail.dart';
import '../../class/videos/heatmap.dart';
import '../../class/youtipie_feed/channel_info_item.dart';
import '../../class/youtipie_feed/playlist_info_item.dart';
import '../../class/youtipie_feed/playlist_info_item_user.dart';
import '../../class/youtipie_feed/yt_feed_base.dart';
import '../../class/youtipie_description/youtipie_description.dart';
import '../../core/enum.dart';
import 'innertube_api.dart';

T? firstWhereOrNull<T>(Iterable<T> values, bool Function(T) test) {
  for (final value in values) {
    if (test(value)) return value;
  }
  return null;
}

T? lastOf<T>(Iterable<T> values) {
  T? last;
  for (final value in values) {
    last = value;
  }
  return last;
}


String _normalizeKey(String key) {
  try {
    return Uri.decodeComponent(key);
  } catch (_) {
    return key;
  }
}

/// Converts InnerTube renderers into the models the app consumes.
abstract final class Renderers {
  static List<YoutiPieThumbnail> thumbnails(Object? node) {
    final result = <YoutiPieThumbnail>[];
    for (final map in walkJson(node)) {
      final sources = map['sources'];
      if (sources is List) {
        for (final source in sources) {
          final url = source is Map ? source['url'] : null;
          if (url is String && url.isNotEmpty) {
            result.add(
              YoutiPieThumbnail(
                url: url.startsWith('//') ? 'https:$url' : url,
                width: source is Map ? (source['width'] as num?)?.toInt() ?? 0 : 0,
                height: source is Map ? (source['height'] as num?)?.toInt() ?? 0 : 0,
              ),
            );
          }
        }
      }
      final list = map['thumbnails'];
      if (list is List) {
        for (final entry in list) {
          if (entry is! Map) continue;
          final url = entry['url'];
          if (url is String && url.isNotEmpty) {
            result.add(
              YoutiPieThumbnail(
                url: url.startsWith('//') ? 'https:$url' : url,
                width: (entry['width'] as num?)?.toInt() ?? 0,
                height: (entry['height'] as num?)?.toInt() ?? 0,
              ),
            );
          }
        }
      }
    }
    final seen = <String>{};
    return result.where((item) => seen.add(item.url)).toList();
  }

  static int? durationSeconds(String? text) {
    if (text == null) return null;
    final parts = text.split(':');
    if (parts.length < 2) return null;
    var total = 0;
    for (final part in parts) {
      final value = int.tryParse(part.trim());
      if (value == null) return null;
      total = total * 60 + value;
    }
    return total;
  }

  static int? countFromText(String? text) {
    if (text == null) return null;
    final match = RegExp(r'([\d.,]+)\s*([KMB]?)', caseSensitive: false).firstMatch(text.replaceAll(' ', ''));
    if (match == null) return null;
    final raw = match.group(1)!.replaceAll(',', '');
    final value = double.tryParse(raw);
    if (value == null) return null;
    final multiplier = switch (match.group(2)?.toUpperCase()) {
      'K' => 1000,
      'M' => 1000000,
      'B' => 1000000000,
      _ => 1,
    };
    return (value * multiplier).round();
  }

  static ChannelInfoItem? _channel(Object? byline, Object? avatar) {
    if (byline is! Map) return null;
    final runs = byline['runs'];
    Map? firstRun;
    if (runs is List && runs.isNotEmpty && runs.first is Map) firstRun = runs.first as Map;
    final name = (runs is List && runs.isNotEmpty ? (runs.first as Map)['text'] : byline['simpleText']) as String?;
    final endpoint = firstRun?['navigationEndpoint'];
    final browse = endpoint is Map ? endpoint['browseEndpoint'] : null;
    final channelId = browse is Map ? browse['browseId'] as String? : null;
    if (name == null && channelId == null) return null;
    return ChannelInfoItem(id: channelId ?? '', title: name, thumbnails: thumbnails(avatar));
  }

  static StreamInfoItem? video(Map<String, dynamic> renderer) {
    final videoId = renderer['videoId'] as String?;
    if (videoId == null || videoId.isEmpty) return null;
    final title = textOf(renderer['title']) ?? textOf(renderer['headline']) ?? '';
    final length = textOf(renderer['lengthText']);
    final views = textOf(renderer['viewCountText']) ?? textOf(renderer['shortViewCountText']);
    final published = textOf(renderer['publishedTimeText']);
    final ownerBadges = renderer['ownerBadges'];
    final badges = <String>[];
    var verified = false;
    if (ownerBadges is List) {
      for (final badge in ownerBadges) {
        final metadata = badge is Map ? badge['metadataBadgeRenderer'] : null;
        if (metadata is Map) {
          final style = metadata['style'] as String?;
          if (style != null) badges.add(style);
          final tooltip = metadata['tooltip'] as String?;
          if (tooltip != null && tooltip.toLowerCase().contains('verified')) verified = true;
        }
      }
    }
    final snippets = renderer['detailedMetadataSnippets'];
    String? description;
    if (snippets is List && snippets.isNotEmpty) {
      final snippet = snippets.first is Map ? (snippets.first as Map)['snippetText'] : null;
      description = textOf(snippet);
    }
    final indexText = textOf(renderer['index']);
    return StreamInfoItem(
      id: videoId,
      title: title,
      shortDescription: description,
      channel: _channel(
        renderer['longBylineText'] ?? renderer['shortBylineText'] ?? renderer['ownerText'],
        renderer['channelThumbnail'] ?? renderer['channelThumbnailSupportedRenderers'],
      ),
      publishedFromText: published ?? '',
      durText: length,
      durSeconds: durationSeconds(length),
      viewsText: views,
      viewsCount: countFromText(views),
      indexInPlaylist: int.tryParse(indexText?.replaceAll(RegExp(r'\D'), '') ?? ''),
      liveThumbs: thumbnails(renderer['thumbnail']),
      isUploaderVerified: verified,
      badges: badges.isEmpty ? null : badges,
      isActuallyShortContent: videoId.length > 11 || renderer.containsKey('reelItemRenderer'),
    );
  }

  static YoutubeFeed? feedItem(Map<String, dynamic> node) {
    if (node['videoRenderer'] is Map) return video(Map<String, dynamic>.from(node['videoRenderer'] as Map));
    if (node['compactVideoRenderer'] is Map) return video(Map<String, dynamic>.from(node['compactVideoRenderer'] as Map));
    if (node['gridVideoRenderer'] is Map) return video(Map<String, dynamic>.from(node['gridVideoRenderer'] as Map));
    if (node['reelItemRenderer'] is Map) return video(Map<String, dynamic>.from(node['reelItemRenderer'] as Map));
    if (node['playlistRenderer'] is Map) return _playlist(Map<String, dynamic>.from(node['playlistRenderer'] as Map));
    if (node['gridPlaylistRenderer'] is Map) return _playlist(Map<String, dynamic>.from(node['gridPlaylistRenderer'] as Map));
    if (node['channelRenderer'] is Map) return _channelItem(Map<String, dynamic>.from(node['channelRenderer'] as Map));
    if (node['gridChannelRenderer'] is Map) return _channelItem(Map<String, dynamic>.from(node['gridChannelRenderer'] as Map));
    if (node['lockupViewModel'] is Map) return _lockup(Map<String, dynamic>.from(node['lockupViewModel'] as Map));
    if (node['musicTwoRowItemRenderer'] is Map) return _musicTwoRow(Map<String, dynamic>.from(node['musicTwoRowItemRenderer'] as Map));
    if (node['musicResponsiveListItemRenderer'] is Map) return _musicListItem(Map<String, dynamic>.from(node['musicResponsiveListItemRenderer'] as Map));
    return null;
  }

  static YoutubeFeed? _musicTwoRow(Map<String, dynamic> renderer) {
    final title = textOf(renderer['title']) ?? '';
    final subtitle = textOf(renderer['subtitle']) ?? '';
    final thumbs = thumbnails(renderer['thumbnailRenderer'] ?? renderer['thumbnail']);
    final nav = renderer['navigationEndpoint'];
    final watch = nav is Map ? nav['watchEndpoint'] : null;
    final browse = nav is Map ? nav['browseEndpoint'] : null;
    final videoId = watch is Map ? watch['videoId'] as String? : null;
    final browseId = browse is Map ? browse['browseId'] as String? : null;
    if (videoId != null && videoId.isNotEmpty) {
      return StreamInfoItem(id: videoId, title: title, liveThumbs: thumbs, publishedFromText: subtitle);
    }
    if (browseId != null && browseId.isNotEmpty) {
      if (browseId.startsWith('UC') || browseId.startsWith('FEmusic')) {
        return ChannelInfoItem(id: browseId, title: title, handler: subtitle, thumbnails: thumbs);
      }
      final playlistId = browseId.startsWith('VL') ? browseId.substring(2) : browseId;
      return PlaylistInfoItem(id: playlistId, title: title, thumbnails: thumbs, subtitle: subtitle);
    }
    return null;
  }

  static YoutubeFeed? _musicListItem(Map<String, dynamic> renderer) {
    final columns = renderer['flexColumns'];
    final parts = <String>[];
    if (columns is List) {
      for (final column in columns) {
        final flex = column is Map ? column['musicResponsiveListItemFlexColumnRenderer'] : null;
        final text = flex is Map ? textOf(flex['text']) : null;
        if (text != null && text.isNotEmpty) parts.add(text);
      }
    }
    final fixed = renderer['fixedColumns'];
    String? duration;
    if (fixed is List && fixed.isNotEmpty) {
      final column = fixed.first is Map ? (fixed.first as Map)['musicResponsiveListItemFixedColumnRenderer'] : null;
      duration = column is Map ? textOf(column['text']) : null;
    }
    final title = parts.isEmpty ? '' : parts.first;
    final subtitle = parts.length > 1 ? parts.sublist(1).join(' • ') : '';
    final thumbs = thumbnails(renderer['thumbnail']);
    final playlistItem = renderer['playlistItemData'];
    final nav = renderer['navigationEndpoint'];
    final watch = nav is Map ? nav['watchEndpoint'] : null;
    final browse = nav is Map ? nav['browseEndpoint'] : null;
    final videoId = (playlistItem is Map ? playlistItem['videoId'] as String? : null) ??
        (watch is Map ? watch['videoId'] as String? : null);
    if (videoId != null && videoId.isNotEmpty) {
      return StreamInfoItem(
        id: videoId,
        title: title,
        liveThumbs: thumbs,
        durText: duration,
        durSeconds: durationSeconds(duration),
        publishedFromText: subtitle,
      );
    }
    final browseId = browse is Map ? browse['browseId'] as String? : null;
    if (browseId != null && browseId.isNotEmpty) {
      if (browseId.startsWith('UC')) return ChannelInfoItem(id: browseId, title: title, handler: subtitle, thumbnails: thumbs);
      final playlistId = browseId.startsWith('VL') ? browseId.substring(2) : browseId;
      return PlaylistInfoItem(id: playlistId, title: title, thumbnails: thumbs, subtitle: subtitle);
    }
    return null;
  }

  static YoutubeFeed? _playlist(Map<String, dynamic> renderer) {
    final id = renderer['playlistId'] as String?;
    if (id == null || id.isEmpty) return null;
    final countText = textOf(renderer['videoCountText']) ?? textOf(renderer['videoCountShortText']);
    return PlaylistInfoItem(
      id: id,
      title: textOf(renderer['title']) ?? '',
      videosCountText: countText,
      videosCount: countFromText(countText),
      thumbnails: thumbnails(renderer['thumbnail'] ?? renderer['thumbnails']),
      subtitle: textOf(renderer['shortBylineText']) ?? '',
    );
  }

  static YoutubeFeed? _channelItem(Map<String, dynamic> renderer) {
    final id = renderer['channelId'] as String?;
    if (id == null || id.isEmpty) return null;
    return ChannelInfoItem(
      id: id,
      title: textOf(renderer['title']),
      handler: textOf(renderer['subscriberCountText']),
      thumbnails: thumbnails(renderer['thumbnail']),
    );
  }

  static YoutubeFeed? _lockup(Map<String, dynamic> lockup) {
    final id = lockup['contentId'] as String?;
    if (id == null || id.isEmpty) return null;
    final type = lockup['contentType'] as String? ?? '';
    final metadata = lockup['metadata'];
    final viewModel = metadata is Map ? metadata['lockupMetadataViewModel'] : null;
    final title = viewModel is Map ? textOf(viewModel['title']) ?? '' : '';
    final rows = viewModel is Map ? viewModel['metadata'] : null;
    final parts = <String>[];
    if (rows is Map) {
      final contentModel = rows['contentMetadataViewModel'];
      final metadataRows = contentModel is Map ? contentModel['metadataRows'] : null;
      if (metadataRows is List) {
        for (final row in metadataRows) {
          final rowParts = row is Map ? row['metadataParts'] : null;
          if (rowParts is List) {
            for (final part in rowParts) {
              final text = part is Map ? textOf(part['text']) : null;
              if (text != null && text.isNotEmpty) parts.add(text);
            }
          }
        }
      }
    }
    final thumbs = thumbnails(lockup['contentImage']);
    if (type.contains('PLAYLIST')) {
      return PlaylistInfoItem(
        id: id,
        title: title,
        videosCountText: parts.length > 1 ? parts[1] : null,
        videosCount: parts.length > 1 ? countFromText(parts[1]) : null,
        thumbnails: thumbs,
        subtitle: parts.isEmpty ? '' : parts.first,
      );
    }
    if (type.contains('CHANNEL')) {
      return ChannelInfoItem(id: id, title: title, handler: parts.isEmpty ? null : parts.first, thumbnails: thumbs);
    }
    final duration = firstWhereOrNull(parts, (part) => part.contains(':'));
    final views = firstWhereOrNull(parts, (part) => part.toLowerCase().contains('view'));
    return StreamInfoItem(
      id: id,
      title: title,
      durText: duration,
      durSeconds: durationSeconds(duration),
      viewsText: views,
      viewsCount: countFromText(views),
      publishedFromText: firstWhereOrNull(parts, (part) => part.contains('ago')) ?? '',
      liveThumbs: thumbs,
    );
  }

  /// Collects feed items from any container shape YouTube happens to return.
  static List<YoutubeFeed> feedItems(Object? root) {
    final result = <YoutubeFeed>[];
    final seen = <String>{};
    for (final node in walkJson(root)) {
      final item = feedItem(node);
      if (item == null) continue;
      final key = switch (item) {
        StreamInfoItem video => 'v:${video.id}',
        PlaylistInfoItem playlist => 'p:${playlist.id}',
        ChannelInfoItem channel => 'c:${channel.id}',
        _ => null,
      };
      if (key == null || !seen.add(key)) continue;
      result.add(item);
    }
    return result;
  }

  static List<PlaylistInfoItemUser> userPlaylists(Object? root) {
    final result = <PlaylistInfoItemUser>[];
    for (final node in walkJson(root)) {
      final renderer = node['lockupViewModel'] ?? node['gridPlaylistRenderer'] ?? node['playlistRenderer'];
      if (renderer is! Map) continue;
      final feed = _lockup(Map<String, dynamic>.from(renderer)) ?? _playlist(Map<String, dynamic>.from(renderer));
      if (feed is! PlaylistInfoItem) continue;
      result.add(
        PlaylistInfoItemUser(
          id: feed.id,
          title: feed.title,
          videosCount: feed.videosCount,
          videosCountText: feed.videosCountText,
          thumbnails: feed.thumbnails,
          privacy: _privacy(renderer),
        ),
      );
    }
    final seen = <String>{};
    return result.where((item) => seen.add(item.id)).toList();
  }

  static PlaylistPrivacy? _privacy(Map renderer) {
    for (final node in walkJson(renderer)) {
      final badge = node['privacyBadge'];
      if (badge is! Map) continue;
      final style = badge['style'] as String? ?? '';
      final label = textOf(badge['label'])?.toLowerCase() ?? '';
      if (style.contains('PRIVATE') || label.contains('private')) return PlaylistPrivacy.private;
      if (style.contains('UNLISTED') || label.contains('unlisted')) return PlaylistPrivacy.unlisted;
      if (style.contains('PUBLIC') || label.contains('public')) return PlaylistPrivacy.public;
    }
    return null;
  }

  static CommentInfoItem? comment(Map<String, dynamic> renderer) {
    final id = renderer['commentId'] as String?;
    if (id == null || id.isEmpty) return null;
    final authorText = textOf(renderer['authorText']);
    final authorEndpoint = renderer['authorEndpoint'];
    final browse = authorEndpoint is Map ? authorEndpoint['browseEndpoint'] : null;
    final votes = textOf(renderer['voteCount']);
    final hearted = renderer['actionButtons'] is Map &&
        walkJson(renderer['actionButtons']).any((node) => node.containsKey('creatorHeart'));
    final replies = textOf(renderer['replyCount']);
    final replyToken = findContinuation(renderer['replies']);
    return CommentInfoItem(
      commentId: id,
      content: YoutipieDescription(rawText: textOf(renderer['contentText']) ?? ''),
      author: CommentAuthor(
        channelId: browse is Map ? browse['browseId'] as String? : null,
        displayName: authorText,
        avatarThumbnailUrl: lastOf(thumbnails(renderer['authorThumbnail']))?.url,
        memberBadgeText: _memberBadge(renderer),
      ),
      authorAvatarUrl: lastOf(thumbnails(renderer['authorThumbnail']))?.url,
      publishedTimeText: textOf(renderer['publishedTimeText']),
      isHearted: hearted,
      likesCount: countFromText(votes),
      likeStatus: _commentLikeStatus(renderer),
      isPinned: renderer['pinnedText'] != null,
      repliesCount: int.tryParse((replies ?? '').replaceAll(RegExp(r'\D'), '')),
      replyContinuation: replyToken,
    );
  }

  static String? _memberBadge(Map renderer) {
    for (final node in walkJson(renderer['authorBadges'])) {
      final badge = node['metadataBadgeRenderer'];
      if (badge is Map) {
        final tooltip = badge['tooltip'] as String?;
        if (tooltip != null && tooltip.isNotEmpty) return tooltip;
      }
    }
    return null;
  }

  static LikeStatus? _commentLikeStatus(Map renderer) {
    for (final node in walkJson(renderer['actionButtons'])) {
      final buttons = node['commentActionButtonsRenderer'];
      if (buttons is! Map) continue;
      final likeButton = buttons['likeButton'];
      final creatorLike = likeButton is Map ? likeButton['creatorLikeButtonRenderer'] : null;
      if (creatorLike is Map && creatorLike['isToggled'] == true) return LikeStatus.liked;
      final toggle = likeButton is Map ? likeButton['toggleButtonRenderer'] : null;
      if (toggle is Map && toggle['isToggled'] == true) return LikeStatus.liked;
    }
    return null;
  }

  static CommentInfoItemBase? reply(Map<String, dynamic> renderer) => comment(renderer);

  static StreamInfoItemNotification? notification(Map<String, dynamic> renderer) {
    final id = renderer['notificationId'] as String?;
    if (id == null || id.isEmpty) return null;
    final nav = renderer['navigationEndpoint'];
    final watch = nav is Map ? nav['watchEndpoint'] : null;
    final browse = nav is Map ? nav['browseEndpoint'] : null;
    final videoId = watch is Map ? watch['videoId'] as String? : null;
    final target = videoId ?? (browse is Map ? browse['browseId'] as String? : null) ?? id;
    final menuActions = <NotificationMenuAction>[];
    for (final node in walkJson(renderer['menu'])) {
      final item = node['menuServiceItemRenderer'];
      if (item is! Map) continue;
      final text = textOf(item['text']);
      if (text != null) menuActions.add(NotificationMenuAction(text: text, type: NotificationMenuActionType.hide));
    }
    final shortMessage = textOf(renderer['shortMessage']) ?? textOf(renderer['message']) ?? '';
    return StreamInfoItemNotification(
      id: target,
      notificationId: id,
      shortText: shortMessage,
      isRead: renderer['read'] == true,
      isComment: shortMessage.toLowerCase().contains('comment'),
      isCommentReply: shortMessage.toLowerCase().contains('replied'),
      thumbs: thumbnails(renderer['thumbnail']),
      uploaderthumbs: thumbnails(renderer['videoThumbnail']),
      menuActions: menuActions,
    );
  }

  static List<StreamInfoItemNotification> notifications(Object? root) {
    final result = <StreamInfoItemNotification>[];
    final seen = <String>{};
    for (final node in walkJson(root)) {
      final renderer = node['notificationRenderer'];
      if (renderer is! Map) continue;
      final item = notification(Map<String, dynamic>.from(renderer));
      if (item == null || !seen.add(item.notificationId)) continue;
      result.add(item);
    }
    return result;
  }

  /// "Most replayed": `heatmapRenderer` markers plus chapter markers, both
  /// carried by the player response's overlay tree.
  static List<YoutiPieHeatmapMarker> heatmap(Object? root) {
    final markers = <YoutiPieHeatmapMarker>[];
    for (final node in walkJson(root)) {
      final renderer = node['heatMarkerRenderer'];
      if (renderer is Map) {
        final start = int.tryParse('${renderer['timeRangeStartMillis']}');
        final duration = int.tryParse('${renderer['markerDurationMillis']}');
        if (start == null || duration == null) continue;
        final intensity = double.tryParse('${renderer['heatMarkerIntensityScoreNormalized']}') ?? 0;
        markers.add(YoutiPieHeatmapMarker(
          start: Duration(milliseconds: start),
          duration: Duration(milliseconds: duration),
          intensity: intensity,
        ));
      }
    }
    markers.sort((a, b) => a.start.compareTo(b.start));
    return markers;
  }

  static List<YoutiPieMusicShelf> musicShelves(Object? root) {
    final shelves = <YoutiPieMusicShelf>[];
    for (final node in walkJson(root)) {
      final renderer = node['musicCarouselShelfRenderer'] ?? node['musicShelfRenderer'] ?? node['musicCardShelfRenderer'];
      if (renderer is! Map) continue;
      final shelf = Map<String, dynamic>.from(renderer);
      final header = shelf['header'];
      final title = textOf(shelf['title']) ??
          (header is Map ? textOf(header['title']) ?? findText(header, 'title') : null) ??
          findText(shelf, 'title') ??
          '';
      final items = <YoutubeFeed>[];
      for (final entry in walkJson(shelf['contents'])) {
        final item = feedItem(entry);
        if (item != null) items.add(item);
      }
      final more = shelf['moreContentButton'];
      final moreButton = more is Map ? more['buttonRenderer'] : null;
      final moreEndpoint = moreButton is Map ? moreButton['navigationEndpoint'] : null;
      final browse = moreEndpoint is Map ? moreEndpoint['browseEndpoint'] : null;
      shelves.add(
        YoutiPieMusicShelf(
          title: title,
          strapline: textOf(shelf['strapline']),
          layout: renderer.containsKey('musicCarouselShelfRenderer') ? YoutiPieMusicShelfLayout.carousel : YoutiPieMusicShelfLayout.list,
          items: items,
          thumbnails: thumbnails(shelf['thumbnail']),
          moreEndpoint: browse is Map && browse['browseId'] is String ? YoutiPieMusicBrowseEndpoint(browse['browseId'] as String) : null,
        ),
      );
    }
    final seen = <String>{};
    return shelves.where((shelf) => seen.add('${shelf.title}:${shelf.items.length}')).toList();
  }

  static List<YoutiPieMusicChip> musicChips(Object? root) {
    final chips = <YoutiPieMusicChip>[];
    for (final node in walkJson(root)) {
      final renderer = node['musicChipCloudRenderer'] ?? node['chipCloudChipRenderer'];
      if (renderer is! Map) continue;
      final title = textOf(renderer['text']) ?? textOf(renderer['chipText']);
      final nav = renderer['navigationEndpoint'];
      final browse = nav is Map ? nav['browseEndpoint'] : null;
      if (title == null || browse is! Map) continue;
      final browseId = browse['browseId'] as String?;
      if (browseId == null) continue;
      chips.add(
        YoutiPieMusicChip(
          endpoint: YoutiPieMusicBrowseEndpoint(browseId),
          title: title,
          isSelected: renderer['isSelected'] == true,
        ),
      );
    }
    return chips;
  }

  static List<YoutiPieMusicFormOption> musicFormOptions(Object? root) {
    final options = <YoutiPieMusicFormOption>[];
    for (final node in walkJson(root)) {
      final renderer = node['musicSortFilterButtonRenderer'] ?? node['dropdownItemRenderer'] ?? node['musicFormOptionRenderer'];
      if (renderer is! Map) continue;
      final title = textOf(renderer['title']) ?? textOf(renderer['label']);
      final value = renderer['value'] as String? ?? title;
      if (title == null || value == null) continue;
      options.add(YoutiPieMusicFormOption(title: title, value: value, isSelected: renderer['isSelected'] == true));
    }
    return options;
  }

  static List<YoutiPieMusicSearchChip> musicSearchChips(Object? root) {
    final chips = <YoutiPieMusicSearchChip>[];
    for (final node in walkJson(root)) {
      final renderer = node['musicSearchFilterButtonRenderer'] ?? node['chipCloudChipRenderer'];
      if (renderer is! Map) continue;
      final title = textOf(renderer['text']);
      final nav = renderer['navigationEndpoint'];
      final search = nav is Map ? nav['searchEndpoint'] : null;
      final params = renderer['params'] as String? ?? (search is Map ? search['params'] as String? : null);
      if (title == null) continue;
      chips.add(YoutiPieMusicSearchChip(title: title, params: params, isSelected: renderer['isSelected'] == true));
    }
    return chips;
  }
  /// Comments arrive in two shapes: legacy `commentRenderer` and the current
  /// `commentViewModel` + `commentEntityPayload` pair.
  static ({List<CommentInfoItem> items, String? continuation, int? commentsCount, String? createParams, Map<CommentsSortType, String> sorters})
      comments(Object? root) {
    final entities = <String, Map>{};
    final entityList = <Map>[];
    for (final node in walkJson(root)) {
      final payload = node['commentEntityPayload'];
      if (payload is! Map) continue;
      final key = payload['key'] as String?;
      final properties = payload['properties'];
      final id = properties is Map ? properties['commentId'] as String? : null;
      if (key != null) entities[_normalizeKey(key)] = payload;
      if (id != null) entities['id:$id'] = payload;
      entityList.add(payload);
    }
    var positional = 0;

    final items = <CommentInfoItem>[];
    for (final node in walkJson(root)) {
      final thread = node['commentThreadRenderer'];
      final viewModel = thread is Map ? thread['commentViewModel'] : node['commentViewModel'];
      if (viewModel is Map) {
        String? key;
        for (final candidate in walkJson(viewModel)) {
          final value = candidate['commentKey'] ?? candidate['commentId'];
          if (value is String && value.isNotEmpty) {
            key = value;
            break;
          }
        }
        var entity = key == null ? null : (entities[_normalizeKey(key)] ?? entities['id:$key']);
        entity ??= positional < entityList.length ? entityList[positional] : null;
        if (entity != null) {
          positional++;
          items.add(_fromEntity(entity, replyToken: thread is Map ? findContinuation(thread['replies']) : null));
          continue;
        }
      }
      final legacy = node['commentRenderer'];
      if (legacy is Map) {
        final comment = Renderers.comment(Map<String, dynamic>.from(legacy));
        if (comment != null) items.add(comment);
      }
    }

    final seen = <String>{};
    final unique = items.where((item) => seen.add(item.commentId)).toList();
    final header = findNode(root, 'commentsHeaderRenderer');
    final countText = header == null ? null : findText(header, 'countText');
    return (
      items: unique,
      continuation: findContinuation(root),
      commentsCount: countFromText(countText),
      createParams: commentCreateParams(root),
      sorters: const <CommentsSortType, String>{},
    );
  }

  static CommentInfoItem _fromEntity(Map entity, {String? replyToken}) {
    final properties = entity['properties'] is Map ? Map<String, dynamic>.from(entity['properties'] as Map) : const <String, dynamic>{};
    final author = entity['author'] is Map ? Map<String, dynamic>.from(entity['author'] as Map) : const <String, dynamic>{};
    final toolbar = entity['toolbar'] is Map ? Map<String, dynamic>.from(entity['toolbar'] as Map) : const <String, dynamic>{};
    final liked = textOf(toolbar['likeCountLiked']);
    final notLiked = textOf(toolbar['likeCountNotliked']);
    final likeStatus = switch ('${toolbar['likeStatus'] ?? ''}') {
      'LIKE' => LikeStatus.liked,
      'DISLIKE' => LikeStatus.disliked,
      'INDIFFERENT' => LikeStatus.undefined,
      _ => null,
    };
    return CommentInfoItem(
      commentId: '${properties['commentId'] ?? ''}',
      content: YoutipieDescription(rawText: textOf(properties['content']) ?? ''),
      author: CommentAuthor(
        channelId: author['channelId'] as String?,
        displayName: author['displayName'] as String?,
        avatarThumbnailUrl: author['avatarThumbnailUrl'] as String?,
        isCurrentUser: author['isCurrentUser'] == true,
        memberBadgeText: null,
      ),
      authorAvatarUrl: author['avatarThumbnailUrl'] as String?,
      publishedTimeText: properties['publishedTime'] as String?,
      likesCount: countFromText(likeStatus == LikeStatus.liked ? liked : notLiked),
      likeStatus: likeStatus,
      repliesCount: int.tryParse((toolbar['replyCount'] ?? '').toString().replaceAll(RegExp(r'\D'), '')),
      replyContinuation: replyToken,
    );
  }

  static ({List<CommentInfoItemBase> items, String? continuation}) commentReplies(Object? root) {
    final parsed = comments(root);
    return (items: parsed.items.cast<CommentInfoItemBase>(), continuation: parsed.continuation);
  }

  static String? commentCreateParams(Object? root) {
    for (final node in walkJson(root)) {
      final endpoint = node['createCommentEndpoint'];
      if (endpoint is! Map) continue;
      final params = endpoint['createCommentParams'] as String?;
      if (params != null && params.isNotEmpty) return params;
    }
    for (final node in walkJson(root)) {
      final params = node['createCommentParams'];
      if (params is String && params.isNotEmpty) return params;
    }
    return null;
  }

  /// Mix/queue entries live in `playlistPanelVideoRenderer`, not in feed renderers.
  static List<StreamInfoItem> playlistPanelVideos(Object? root) {
    final items = <StreamInfoItem>[];
    final seen = <String>{};
    for (final node in walkJson(root)) {
      final renderer = node['playlistPanelVideoRenderer'];
      if (renderer is! Map) continue;
      final videoId = renderer['videoId'] as String?;
      if (videoId == null || !seen.add(videoId)) continue;
      final length = textOf(renderer['lengthText']);
      items.add(
        StreamInfoItem(
          id: videoId,
          title: textOf(renderer['title']) ?? '',
          durText: length,
          durSeconds: durationSeconds(length),
          channel: _channel(renderer['longBylineText'] ?? renderer['shortBylineText'], null),
          liveThumbs: thumbnails(renderer['thumbnail']),
        ),
      );
    }
    return items;
  }

  /// "Not interested" tokens, keyed by the video they apply to.
  static Map<String, String> feedbackTokens(Object? root) {
    final tokens = <String, String>{};
    for (final node in walkJson(root)) {
      final endpoint = node['feedbackEndpoint'];
      if (endpoint is! Map) continue;
      final token = endpoint['feedbackToken'] as String?;
      if (token == null || token.isEmpty) continue;
      final videoId = _videoIdNear(root, node) ?? endpoint['contentId'] as String?;
      if (videoId != null) tokens[videoId] = token;
    }
    return tokens;
  }

  static Map<String, String> notificationFeedbackTokens(Object? root) {
    final tokens = <String, String>{};
    for (final node in walkJson(root)) {
      final renderer = node['notificationRenderer'];
      if (renderer is! Map) continue;
      final id = renderer['notificationId'] as String?;
      if (id == null) continue;
      for (final candidate in walkJson(renderer['menu'])) {
        final endpoint = candidate['feedbackEndpoint'];
        if (endpoint is! Map) continue;
        final token = endpoint['feedbackToken'] as String?;
        if (token != null && token.isNotEmpty) {
          tokens[id] = token;
          break;
        }
      }
    }
    return tokens;
  }

  static String? _videoIdNear(Object? root, Map node) {
    for (final candidate in walkJson(node)) {
      final id = candidate['videoId'];
      if (id is String && id.isNotEmpty) return id;
    }
    return null;
  }
}

/// Channel header parsing, shared by the channel page and about tab.
abstract final class ChannelRenderers {
  static YoutiPieChannelInfo info(Map<String, dynamic> root) {
    final metadata = findNode(root, 'channelMetadataRenderer');
    final header = findNode(root, 'pageHeaderRenderer');
    final title = textOf(metadata?['title']) ??
        textOf(header?['pageTitle']) ??
        findText(header ?? const <String, dynamic>{}, 'title') ??
        findText(root, 'title') ??
        '';
    final subscriberText = _subscriberText(root);
    return YoutiPieChannelInfo(
      id: _channelId(root) ?? '',
      title: title,
      handler: _handle(root),
      subscribersCount: Renderers.countFromText(subscriberText),
      subscribersCountText: subscriberText,
      thumbnails: Renderers.thumbnails(findNode(header, 'avatar') ?? findNode(root, 'avatar')),
    );
  }

  static String? _channelId(Map<String, dynamic> root) {
    for (final node in walkJson(root)) {
      final id = node['channelId'];
      if (id is String && id.isNotEmpty) return id;
      final browse = node['browseEndpoint'];
      if (browse is Map && browse['browseId'] is String && (browse['browseId'] as String).startsWith('UC')) {
        return browse['browseId'] as String;
      }
    }
    return null;
  }

  static String? _handle(Map<String, dynamic> root) {
    for (final node in walkJson(root)) {
      final canonical = node['canonicalBaseUrl'];
      if (canonical is String && canonical.startsWith('/@')) return canonical.substring(1);
    }
    return null;
  }

  static String? _subscriberText(Map<String, dynamic> root) {
    for (final node in walkJson(root)) {
      final text = textOf(node['subscriberCountText']);
      if (text != null && text.toLowerCase().contains('subscriber')) return text;
      final metadata = node['metadataParts'];
      if (metadata is List) {
        for (final part in metadata) {
          final value = part is Map ? textOf(part['text']) : null;
          if (value != null && value.toLowerCase().contains('subscriber')) return value;
        }
      }
    }
    return null;
  }
}
