import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:html/parser.dart' as parser;
import 'package:logging/logging.dart';

import '../../../youtube_explode_dart.dart';
import '../../extensions/helpers_extension.dart';
import '../../retry.dart';
import '../models/initial_data.dart';
import '../models/youtube_page.dart';

///
class SearchPage extends YoutubePage<_InitialData> {
  ///
  final String queryString;

  final List<SearchResult>? _contentOverride;

  late final List<SearchResult> searchContent =
      _contentOverride ?? initialData.searchContent;

  late final List<SearchResult> relatedVideos = initialData.relatedVideos;

  late final int estimatedResults = initialData.estimatedResults;

  /// InitialData
  SearchPage.id(this.queryString, _InitialData initialData)
      : _contentOverride = null,
        super.fromInitialData(initialData);

  SearchPage.fromContent(this.queryString, List<SearchResult> content)
      : _contentOverride = content,
        super.fromInitialData(_InitialData(<String, dynamic>{}));

  Future<SearchPage?> nextPage(YoutubeHttpClient httpClient) async {
    if (initialData.continuationToken?.isEmpty == null ||
        initialData.estimatedResults == 0) {
      return null;
    }

    final data = await httpClient.sendContinuation(
        'search', initialData.continuationToken!);
    return SearchPage.id(queryString, _InitialData(data));
  }

  ///
  static Future<SearchPage> get(
    YoutubeHttpClient httpClient,
    String queryString, {
    SearchFilter filter = const SearchFilter(''),
  }) async {
    final url =
        'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(queryString)}&sp=${filter.value}';
    try {
      final page = await retry(httpClient, () async {
        final raw = await httpClient.getString(url);
        return SearchPage.parse(raw, queryString);
      });
      if (page.searchContent.isNotEmpty) {
        return page;
      }
    } catch (_) {
      // Bot checks and consent interstitials can replace the results page;
      // the InnerTube endpoint still answers.
    }
    final fallback = await retry(
      httpClient,
      () => _searchViaInnertube(httpClient, queryString, filter),
    );
    return SearchPage.fromContent(queryString, fallback);
    // ask for next page
  }

  static Future<List<SearchResult>> _searchViaInnertube(
    YoutubeHttpClient httpClient,
    String queryString,
    SearchFilter filter,
  ) async {
    const userAgent =
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';
    final raw = await httpClient.postString(
      'https://www.youtube.com/youtubei/v1/search?prettyPrint=false',
      body: {
        'context': {
          'client': {
            'clientName': 'VISIONOS',
            'clientVersion': '1.02',
            'deviceMake': 'Apple',
            'deviceModel': 'RealityDevice17,1',
            'userAgent': userAgent,
            'osName': 'visionOS',
            'osVersion': '26.5.23O471',
            'hl': 'en',
            'timeZone': 'UTC',
            'utcOffsetMinutes': 0,
          },
        },
        'query': queryString,
      },
      headers: {
        'User-Agent': userAgent,
        'X-Youtube-Client-Name': 'VISIONOS',
        'X-Youtube-Client-Version': '1.02',
        'Origin': 'https://www.youtube.com',
      },
    );
    final root = json.decode(raw) as Map<String, dynamic>;
    final contents = root['contents'] as Map<String, dynamic>?;
    final sectionList = contents?['sectionListRenderer'] ??
        (contents?['twoColumnSearchResultsRenderer']?['primaryContents']
            ?['sectionListRenderer']);
    final sections = sectionList?['contents'] as List<dynamic>? ?? const [];
    final results = <SearchResult>[];
    for (final section in sections) {
      if (section is! Map) continue;
      final items =
          (section['itemSectionRenderer'] as Map?)?['contents'] as List? ??
              const [];
      for (final item in items) {
        if (item is! Map) continue;
        final video = item['videoRenderer'] ?? item['compactVideoRenderer'];
        if (video is Map) {
          results.add(_parseVideo(video));
          continue;
        }
        final playlist =
            item['playlistRenderer'] ?? item['compactPlaylistRenderer'];
        if (playlist is Map) {
          results.add(_parsePlaylist(playlist));
          continue;
        }
        final channel =
            item['channelRenderer'] ?? item['compactChannelRenderer'];
        if (channel is Map) {
          results.add(_parseChannel(channel));
        }
      }
    }
    if (filter.value == TypeFilters.video.value) {
      return results.whereType<SearchVideo>().toList();
    }
    if (filter.value == TypeFilters.channel.value) {
      return results.whereType<SearchChannel>().toList();
    }
    if (filter.value == TypeFilters.playlist.value) {
      return results.whereType<SearchPlaylist>().toList();
    }
    return results;
  }

  static String _text(dynamic node) {
    if (node == null) return '';
    if (node is String) return node;
    if (node is Map) {
      final simple = node['simpleText'];
      if (simple is String) return simple;
      final runs = node['runs'];
      if (runs is List) {
        return runs
            .whereType<Map>()
            .map((run) => run['text'] as String? ?? '')
            .join();
      }
    }
    return '';
  }

  static List<Thumbnail> _thumbnails(dynamic node) {
    final thumbnails = node is Map ? node['thumbnails'] : null;
    if (thumbnails is! List) return const [];
    return thumbnails.whereType<Map>().map((thumb) {
      return Thumbnail(
        Uri.parse(thumb['url'] as String? ?? ''),
        (thumb['height'] as num?)?.toInt() ?? 0,
        (thumb['width'] as num?)?.toInt() ?? 0,
      );
    }).where((thumb) => thumb.url.hasScheme).toList();
  }

  static String _channelId(Map video) {
    final direct = video['channelId'];
    if (direct is String && direct.isNotEmpty) return direct;
    for (final key in ['ownerText', 'longBylineText', 'shortBylineText']) {
      final runs = (video[key] as Map?)?['runs'];
      if (runs is List) {
        for (final run in runs) {
          if (run is! Map) continue;
          final browse = (run['navigationEndpoint'] as Map?)
              ?['browseEndpoint'] as Map?;
          final id = browse?['browseId'];
          if (id is String && id.isNotEmpty) return id;
        }
      }
    }
    return '';
  }

  static int _count(dynamic node) {
    final digits = _text(node).replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  static bool _isLive(Map video) {
    final overlays = video['thumbnailOverlays'];
    if (overlays is List) {
      for (final overlay in overlays) {
        if (overlay is! Map) continue;
        final status = overlay['thumbnailOverlayTimeStatusRenderer'];
        if (status is Map && status['style'] == 'LIVE') return true;
      }
    }
    final badges = video['badges'];
    if (badges is List) {
      for (final badge in badges) {
        if (badge is Map && badge['metadataBadgeRenderer']?['style'] == 'BADGE_STYLE_TYPE_LIVE_NOW') {
          return true;
        }
      }
    }
    return false;
  }

  static SearchResult _parseVideo(Map video) {
    final id = video['videoId'] as String? ?? '';
    return SearchVideo(
      VideoId(id),
      _text(video['title']),
      _text(video['ownerText'] ??
          video['longBylineText'] ??
          video['shortBylineText']),
      _text(video['descriptionSnippet']),
      _text(video['lengthText']),
      _count(video['viewCountText']),
      _thumbnails(video['thumbnail']),
      _text(video['publishedTimeText']).isEmpty
          ? null
          : _text(video['publishedTimeText']),
      _isLive(video),
      _channelId(video),
    );
  }

  static SearchResult _parsePlaylist(Map playlist) {
    return SearchPlaylist(
      PlaylistId(playlist['playlistId'] as String? ?? ''),
      _text(playlist['title']),
      _count(playlist['videoCountText'] ?? playlist['videoCount']),
      _thumbnails(playlist['thumbnail']),
    );
  }

  static SearchResult _parseChannel(Map channel) {
    return SearchChannel(
      ChannelId(channel['channelId'] as String? ?? ''),
      _text(channel['title']),
      _text(channel['descriptionSnippet']),
      _count(channel['videoCountText'] ?? channel['subscriberCountText']),
      _thumbnails(channel['thumbnail']),
    );
  }

  ///
  SearchPage.parse(String raw, this.queryString)
      : _contentOverride = null,
        super(parser.parse(raw), (root) => _InitialData(root));
}

class _InitialData extends InitialData {
  static final _logger = Logger('YoutubeExplode.Search.InitialData');

  _InitialData(super.root);

  List<JsonMap>? getContentContext() {
    if (root['contents'] != null) {
      final sectionContents = root.getJson<List<dynamic>>(
        'contents/twoColumnSearchResultsRenderer/primaryContents/sectionListRenderer/contents',
      );
      final firstSection = sectionContents?.firstOrNull as JsonMap?;
      return firstSection
          ?.getJson<List<dynamic>>('itemSectionRenderer/contents')
          ?.cast<JsonMap>();
    }
    if (root['onResponseReceivedCommands'] != null) {
      final commands =
          root.getJson<List<dynamic>>('onResponseReceivedCommands');
      final firstCmd = commands?.firstOrNull as JsonMap?;
      final continuationItems = firstCmd?.getJson<List<dynamic>>(
        'appendContinuationItemsAction/continuationItems',
      );
      final firstItem = continuationItems?.firstOrNull as JsonMap?;
      return firstItem
          ?.getJson<List<dynamic>>('itemSectionRenderer/contents')
          ?.cast<JsonMap>();
    }
    return null;
  }

  String? _getContinuationToken() {
    if (root['contents'] != null) {
      final contents = root.getJson<List<dynamic>>(
        'contents/twoColumnSearchResultsRenderer/primaryContents/sectionListRenderer/contents',
      );

      if (contents == null || contents.length <= 1) {
        return null;
      }
      return (contents.elementAtSafe(1) as JsonMap?)?.getJson<String>(
        'continuationItemRenderer/continuationEndpoint/continuationCommand/token',
      );
    }
    if (root['onResponseReceivedCommands'] != null) {
      final commands =
          root.getJson<List<dynamic>>('onResponseReceivedCommands');
      final firstCmd = commands?.firstOrNull as JsonMap?;
      final continuationItems = firstCmd?.getJson<List<dynamic>>(
        'appendContinuationItemsAction/continuationItems',
      );
      return (continuationItems?.elementAtSafe(1) as JsonMap?)?.getJson<String>(
        'continuationItemRenderer/continuationEndpoint/continuationCommand/token',
      );
    }
    return null;
  }

  // Contains only [SearchVideo] or [SearchPlaylist]
  late final List<SearchResult> searchContent =
      getContentContext()?.map(_parseContent).nonNulls.toList() ?? const [];

  List<SearchResult> get relatedVideos {
    final context = getContentContext();
    final shelf = context?.where((e) => e['shelfRenderer'] != null).firstOrNull;
    final items = shelf?.getJson<List<dynamic>>(
      'shelfRenderer/content/verticalListRenderer/items',
    );
    return items?.map((e) => _parseContent(e as JsonMap?)).nonNulls.toList() ??
        const [];
  }

  late final String? continuationToken = _getContinuationToken();

  late final int estimatedResults =
      int.parse(root.getT<String>('estimatedResults') ?? '0');

  String _getChannelId(Map<String, dynamic> renderer) {
    final navEndpoint = renderer
        .getJson<Map<String, dynamic>>('ownerText/runs/0/navigationEndpoint')!;

    if (navEndpoint['browseEndpoint'] != null) {
      return navEndpoint.getJson<String>('browseEndpoint/browseId')!;
    }
    if (navEndpoint['showDialogCommand'] != null) {
      return navEndpoint.getJson<String>(
          'showDialogCommand/panelLoadingStrategy/inlineContent/dialogViewModel/customContent/listViewModel/listItems/0/listItemViewModel/rendererContext/commandContext/onTap/innertubeCommand/browseEndpoint/browseId')!;
    }
    _logger.warning('Could not parse channelId from search result');
    return '';
  }

  SearchResult? _parseContent(JsonMap? content) {
    if (content == null) {
      return null;
    }
    if (content['videoRenderer'] != null) {
      final renderer = content.getJson<JsonMap>('videoRenderer')!;

      return SearchVideo(
          VideoId(renderer.getT<String>('videoId')!),
          renderer
              .getJson<List<dynamic>>('title/runs')!
              .cast<Map<dynamic, dynamic>>()
              .parseRuns(),
          renderer
              .getJson<List<dynamic>>('ownerText/runs')!
              .cast<Map<dynamic, dynamic>>()
              .parseRuns(),
          renderer
                  .getJson<List<dynamic>>(
                    'detailedMetadataSnippets/0/snippetText/runs',
                  )
                  ?.cast<Map<dynamic, dynamic>>()
                  .parseRuns() ??
              '',
          renderer.getJson<String>('lengthText/simpleText') ?? '',
          int.parse(
            renderer
                    .getJson<String>('viewCountText/simpleText')
                    ?.stripNonDigits()
                    .nullIfWhitespace ??
                renderer
                    .getJson<List<dynamic>>('viewCountText/runs')
                    ?.cast<JsonMap>()
                    .firstOrNull
                    ?.getT<String>('text')
                    ?.stripNonDigits()
                    .nullIfWhitespace ??
                '0',
          ),
          (renderer.getJson<List<dynamic>>('thumbnail/thumbnails') ?? const [])
              .map(
                (e) => Thumbnail(
                  Uri.parse((e as Map)['url'] as String),
                  (e)['height'],
                  (e)['width'],
                ),
              )
              .toList(),
          renderer.getJson<String>('publishedTimeText/simpleText'),
          renderer
                  .getJson<List<dynamic>>('viewCountText/runs')
                  ?.cast<JsonMap>()
                  .elementAtSafe(1)
                  ?.getT<String>('text')
                  ?.trim() ==
              'watching',
          _getChannelId(renderer));
    }

    if (content['radioRenderer'] != null ||
        content['playlistRenderer'] != null) {
      final renderer = content.getJson<JsonMap>('radioRenderer') ??
          content.getJson<JsonMap>('playlistRenderer')!;

      final thumbnails =
          renderer.getJson<List<dynamic>>('thumbnails/0/thumbnails') ??
              const [];
      return SearchPlaylist(
        PlaylistId(renderer.getT<String>('playlistId')!),
        renderer.getJson<String>('title/simpleText')!,
        renderer
                .getJson<List<dynamic>>('videoCountText/runs')
                ?.cast<Map<dynamic, dynamic>>()
                .parseRuns()
                .parseInt() ??
            0,
        thumbnails
            .map((e) => Thumbnail(
                  Uri.parse((e as Map)['url'] as String),
                  (e)['height'],
                  (e)['width'],
                ))
            .toList(),
      );
    }
    if (content['channelRenderer'] != null) {
      final renderer = content.getJson<JsonMap>('channelRenderer')!;

      return SearchChannel(
        ChannelId(renderer.getT<String>('channelId')!),
        renderer.getJson<String>('title/simpleText')!,
        renderer
                .getJson<List<dynamic>>('descriptionSnippet/runs')
                ?.cast<Map<dynamic, dynamic>>()
                .parseRuns() ??
            '',
        renderer
                .getJson<List<dynamic>>('videoCountText/runs')
                ?.cast<JsonMap>()
                .first
                .getT<String>('text')
                .parseInt() ??
            -1,
        (renderer.getJson<List<dynamic>>('thumbnail/thumbnails') ?? const [])
            .map((e) => Thumbnail(Uri.parse('https:${(e as Map)['url']}'),
                (e)['height'], (e)['width']))
            .toList(),
      );
    }
    if (content['lockupViewModel'] != null) {
      final viewModel = content.getJson<JsonMap>('lockupViewModel')!;

      final type = viewModel.getT<String>('contentType');
      if (type != 'LOCKUP_CONTENT_TYPE_PLAYLIST') {
        return null;
      }

      final thumbnails = viewModel
          .getJson<List<dynamic>>(
              'contentImage/collectionThumbnailViewModel/primaryThumbnail/thumbnailViewModel/image/sources')!
          .cast<Map<String, dynamic>>();
      return SearchPlaylist(
          PlaylistId(viewModel.getT<String>('contentId')!),
          viewModel.getJson<String>(
              'metadata/lockupMetadataViewModel/title/content')!,
          viewModel
                  .getJson<String>(
                      'contentImage/collectionThumbnailViewModel/primaryThumbnail/thumbnailViewModel/overlays/0/thumbnailOverlayBadgeViewModel/thumbnailBadges/0/thumbnailBadgeViewModel/text')!
                  .parseInt() ??
              0,
          thumbnails
              .map((e) =>
                  Thumbnail(Uri.parse(e['url']), e['height'], e['width']))
              .toList());
    }
    // Here ignore 'horizontalCardListRenderer' & 'shelfRenderer'
    return null;
  }
}
