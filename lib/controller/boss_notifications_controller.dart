import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:xml/xml.dart';
import 'package:youtipie/class/search_filters.dart';
import 'package:youtipie/class/stream_info_item/stream_info_item.dart';

import 'package:namida/class/track.dart';
import 'package:namida/controller/boss_catalog_controller.dart';
import 'package:namida/controller/boss_release_watcher.dart';
import 'package:namida/controller/history_controller.dart';
import 'package:namida/controller/indexer_controller.dart';
import 'package:namida/controller/miniplayer_controller.dart';
import 'package:namida/controller/notification_controller.dart';
import 'package:namida/controller/player_controller.dart';
import 'package:namida/controller/settings_controller.dart';
import 'package:namida/core/boss_artist.dart';
import 'package:namida/core/boss_artwork.dart';
import 'package:namida/core/boss_catalog.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/constants.dart';
import 'package:namida/core/enums.dart';
import 'package:namida/youtube/class/youtube_id.dart';
import 'package:namida/youtube/controller/youtube_info_controller.dart';
import 'package:namida/youtube/yt_utils.dart';

/// Builds and schedules the six daily notification slots.
///
/// The first and last slots are always Bossblingzs. The four middle slots are
/// personalised from the user's own listening data. Every track and video is
/// checked by [BossArtist] so the artist without the trailing `s` never leaks
/// into a featured slot.
class BossNotificationsService {
  static final BossNotificationsService inst = BossNotificationsService._();

  BossNotificationsService._();

  bool _initialized = false;
  bool _refreshingVideos = false;
  final _appReady = Completer<void>();
  String? _pendingPayload;
  List<_BossVideo> _videos = [];
  DateTime? _lastScheduleDay;

  Future<void> initialize() async {
    if (_initialized) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    _initialized = true;

    NotificationManager.onBossNotificationTap = (payload) => unawaited(handlePayload(payload));
    settings.dailyBossNotifications.addListener(_onSettingChanged);

    _videos = Branding.featuredArtistFallbackVideos.map((video) => _BossVideo(id: video.id, title: video.title)).toList();

    try {
      await NotificationManager.waitForInit.timeout(const Duration(seconds: 15));
    } catch (_) {}
    await NotificationManager.instance.ensurePermissionGranted();
    final initialPayload = await NotificationManager.takeInitialBossPayload();
    if (initialPayload != null) unawaited(handlePayload(initialPayload));

    await ensureScheduled(force: true);
    unawaited(_refreshVideos());
    unawaited(BossReleaseWatcher.inst.start());
  }

  /// Called after the player and navigation stack are ready.
  void markAppReady() {
    if (!_appReady.isCompleted) _appReady.complete();
    final pending = _pendingPayload;
    _pendingPayload = null;
    if (pending != null) unawaited(handlePayload(pending));
  }

  Future<void> ensureScheduled({bool force = false}) async {
    final today = DateTime.now();
    if (!force && _lastScheduleDay != null && _isSameDay(_lastScheduleDay!, today)) return;
    _lastScheduleDay = today;
    await _scheduleDaily();
  }

  Future<void> _scheduleDaily() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      await NotificationManager.cancelBossDailyNotifications();
      if (!settings.dailyBossNotifications.value) return;

      final location = tz.getLocation(Branding.dailyNotificationTimezone);
      final now = tz.TZDateTime.now(location);
      final bossPicks = _bossPicks();
      const slots = Branding.dailyNotificationSlots;

      for (var day = 0; day < Branding.dailyNotificationDaysAhead; day++) {
        for (var slot = 0; slot < slots.length; slot++) {
          final time = slots[slot];
          final date = tz.TZDateTime(location, now.year, now.month, now.day + day, time.$1, time.$2);
          if (!date.isAfter(now)) continue;

          final isFeaturedSlot = slot == 0 || slot == slots.length - 1;
          final pick = isFeaturedSlot ? _pickBoss(bossPicks, day, slot) : _pickGeneral(day, slot) ?? _pickBoss(bossPicks, day, slot);
          if (pick == null) continue;

          final id = Branding.dailyNotificationFirstId + day * 10 + slot;
          await NotificationManager.scheduleBossDailyNotification(
            id: id,
            title: pick.title,
            body: pick.body,
            date: date,
            payload: pick.payload,
            imagePath: pick.imagePath,
            imageUrl: pick.imageUrl,
          );
        }
      }
    } catch (_) {}
  }

  void _onSettingChanged() {
    if (settings.dailyBossNotifications.value) {
      unawaited(ensureScheduled(force: true));
    } else {
      unawaited(NotificationManager.cancelBossDailyNotifications());
    }
  }

  List<_NotificationPick> _bossPicks() {
    final picks = <_NotificationPick>[];
    final seen = <String>{};

    // The full cross-platform catalog is the notification source of truth.
    for (final song in BossCatalog.songs) {
      if (!seen.add(song.key)) continue;
      final payload = switch (song.source) {
        BossSongSource.audiomack => _trackPayload(song.audiomackPath!),
        BossSongSource.youtube => _youtubePayload(song.youtubeId!),
      };
      picks.add(
        _NotificationPick(
          title: Branding.featuredArtistDisplayName,
          body: '"${song.title}" - ${song.artist}',
          payload: payload,
          imageUrl: song.artworkUrl,
        ),
      );
    }

    // Local downloads are the fallback when the bundled catalog is unavailable.
    if (picks.isEmpty) {
      for (final track in _bossTracks()) {
        final ext = track.toTrackExtOrNull();
        if (ext == null || !BossArtist.matchesTrack(ext)) continue;
        if (!seen.add('track:${ext.title.toLowerCase()}')) continue;
        picks.add(
          _NotificationPick(
            title: Branding.featuredArtistDisplayName,
            body: '"${ext.title}"',
            payload: _trackPayload(track.path),
            imagePath: ext.pathToImage,
          ),
        );
      }

      for (final video in _videos) {
        if (!BossArtist.matchesVideoTitle(video.title)) continue;
        if (!seen.add('yt:${video.id}')) continue;
        picks.add(
          _NotificationPick(
            title: Branding.featuredArtistDisplayName,
            body: '"${video.title}"',
            payload: _youtubePayload(video.id),
            imageUrl: 'https://i.ytimg.com/vi/${video.id}/hqdefault.jpg',
          ),
        );
      }
    }
    return picks;
  }

  List<Track> _bossTracks() {
    final tracks = Indexer.inst.tracksInfoList.value.where((track) {
      final ext = track.toTrackExtOrNull();
      return ext != null && BossArtist.matchesTrack(ext);
    }).toList();
    tracks.sort((a, b) => _listensOf(b).compareTo(_listensOf(a)));
    return tracks;
  }

  _NotificationPick? _pickGeneral(int day, int slot) {
    return switch (slot) {
      1 => _pickMostPlayed(day),
      2 => _pickTopArtist(day),
      3 => _pickRecentlyAdded(day),
      4 => _pickRediscover(day),
      _ => null,
    };
  }

  _NotificationPick? _pickBoss(List<_NotificationPick> picks, int day, int slot) {
    if (picks.isEmpty) return null;
    final offset = slot == 0 ? 0 : 1;
    return picks[(day * 2 + offset) % picks.length];
  }

  _NotificationPick? _pickMostPlayed(int day) {
    final entries = _topListensEntries();
    if (entries.isEmpty) return null;
    final track = entries[day % (entries.length < 20 ? entries.length : 20)].key;
    return _trackPick(track, 'Most played in your library');
  }

  _NotificationPick? _pickTopArtist(int day) {
    final listensByArtist = <String, int>{};
    for (final entry in _topListensEntries()) {
      final ext = entry.key.toTrackExtOrNull();
      if (ext == null) continue;
      final artists = ext.artistsList.isEmpty ? <String>[ext.originalArtist] : ext.artistsList;
      for (final artist in artists) {
        if (artist.trim().isEmpty) continue;
        listensByArtist[artist] = (listensByArtist[artist] ?? 0) + entry.value;
      }
    }
    if (listensByArtist.isEmpty) return null;

    final topArtists = listensByArtist.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final artist = topArtists[day % (topArtists.length < 10 ? topArtists.length : 10)].key;
    final candidates = Indexer.inst.tracksInfoList.value.where((track) {
      final ext = track.toTrackExtOrNull();
      if (ext == null) return false;
      final artists = ext.artistsList.isEmpty ? <String>[ext.originalArtist] : ext.artistsList;
      return artists.any((name) => name.toLowerCase() == artist.toLowerCase());
    }).toList();
    if (candidates.isEmpty) return null;
    return _trackPick(candidates[day % candidates.length], 'Top artist pick');
  }

  _NotificationPick? _pickRecentlyAdded(int day) {
    final tracks = Indexer.inst.recentlyAddedTracksSorted();
    if (tracks.isEmpty) return null;
    return _trackPick(tracks[day % (tracks.length < 20 ? tracks.length : 20)], 'Recently added');
  }

  _NotificationPick? _pickRediscover(int day) {
    final entries = _topListensEntries();
    if (entries.isEmpty) return null;
    final limit = entries.length < 50 ? entries.length : 50;
    return _trackPick(entries[(day * 7 + 3) % limit].key, 'Rediscover a favourite');
  }

  List<MapEntry<Track, int>> _topListensEntries() {
    final entries = HistoryController.inst.topTracksMapListens.value.entriesSortedByValueCount.toList();
    entries.sort((a, b) => b.value.compareTo(a.value));
    return entries;
  }

  int _listensOf(Track track) => HistoryController.inst.topTracksMapListens.value[track]?.length ?? 0;

  _NotificationPick? _trackPick(Track track, String title) {
    final ext = track.toTrackExtOrNull();
    if (ext == null) return null;
    final artist = ext.artistsList.isEmpty ? ext.originalArtist : ext.artistsList.join(', ');
    return _NotificationPick(
      title: title,
      body: artist.isEmpty ? ext.title : '"${ext.title}" - $artist',
      payload: _trackPayload(track.path),
      imagePath: ext.pathToImage,
    );
  }

  String _trackPayload(String path) => _payload({'k': 'track', 'v': path});

  String _youtubePayload(String id) => _payload({'k': 'yt', 'v': id});

  String _payload(Map<String, String> data) => '${Branding.dailyNotificationPayloadPrefix}${jsonEncode(data)}';

  Future<void> handlePayload(String payload) async {
    if (!payload.startsWith(Branding.dailyNotificationPayloadPrefix)) return;
    if (!_appReady.isCompleted) {
      _pendingPayload = payload;
      return;
    }

    try {
      BossCatalogController.registerTracks();
      final decoded = jsonDecode(payload.substring(Branding.dailyNotificationPayloadPrefix.length));
      if (decoded is! Map) return;
      final kind = decoded['k'];
      final value = decoded['v'];
      if (value is! String || value.isEmpty) return;

      if (kind == 'track') {
        final title = decoded['t'];
        final artist = decoded['a'];
        final art = decoded['art'];
        if (title is String && title.isNotEmpty) {
          _registerDynamicTrack(
            value,
            title,
            artist is String && artist.isNotEmpty ? artist : Branding.featuredArtistDisplayName,
            art is String ? art : null,
          );
        }
      }

      if (kind == 'yt') {
        YTUtils.expandMiniplayer();
        await Player.inst.playOrPause(
          0,
          [YoutubeID(id: value, playlistID: null)],
          QueueSourceYoutubeID.ytExternalLink,
          gentlePlay: true,
        );
      } else if (kind == 'track') {
        await Player.inst.playOrPause(0, [Track.explicit(value)], QueueSource.mostPlayed, gentlePlay: true);
        WidgetsBinding.instance.addPostFrameCallback((_) => MiniPlayerController.inst.snapToExpanded(haptic: false));
      }
    } catch (_) {}
  }

  /// Release notifications carry their own metadata so a cold start from the
  /// notification can render title, artist and artwork before the watcher runs.
  static void _registerDynamicTrack(String path, String title, String artist, String? artUrl) {
    if (Indexer.inst.externalTracksMappedByPath.containsKey(path)) return;
    Indexer.inst.externalTracksMappedByPath[path] = kDummyExtendedTrack.copyWith(
      title: title,
      originalArtist: artist,
      artistsList: [artist],
      albumArtist: artist,
      albumArtistsList: [artist],
      path: path,
      format: 'Audiomack',
      hasNoEmbeddedArtwork: true,
      generatePathHash: false,
    );
    if (artUrl != null && artUrl.isNotEmpty) BossArtwork.byPath[path] = artUrl;
  }

  Future<void> _refreshVideos() async {
    if (_refreshingVideos) return;
    _refreshingVideos = true;
    try {
      final fetched = await _fetchChannelVideos().timeout(const Duration(seconds: 25));
      if (fetched.isEmpty) return;
      final changed = fetched.length != _videos.length || fetched.any((video) => !_videos.any((existing) => existing.id == video.id));
      if (!changed) return;
      _videos = fetched;
      await ensureScheduled(force: true);
    } catch (_) {
    } finally {
      _refreshingVideos = false;
    }
  }

  Future<List<_BossVideo>> _fetchChannelVideos() async {
    final videos = <_BossVideo>[];
    final seen = <String>{};
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      for (final channelId in Branding.featuredArtistYoutubeChannelIds) {
        try {
          final request = await client.getUrl(Uri.parse('${Branding.youtubeChannelFeedUrl}$channelId'));
          request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0');
          final response = await request.close().timeout(const Duration(seconds: 10));
          if (response.statusCode != HttpStatus.ok) continue;
          final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
          final document = XmlDocument.parse(body);
          for (final entry in document.findAllElements('entry')) {
            final title = _childText(entry, 'title');
            if (title == null || !BossArtist.matchesVideoTitle(title)) continue;
            final videoId = _childText(entry, 'videoId');
            if (videoId == null || videoId.isEmpty || !seen.add(videoId)) continue;
            videos.add(_BossVideo(id: videoId, title: title));
          }
        } catch (_) {}
      }
    } finally {
      client.close(force: true);
    }

    // Channel feeds are the reliable path. Search fills in any additional
    // Bossblingzs uploads from channels not listed in Branding.
    try {
      await YoutubeInfoController.waitForInit.timeout(const Duration(seconds: 20), onTimeout: () {});
      final result = await YoutubeInfoController.search.search(
        Branding.featuredArtistName,
        filters: const YoutiPieSearchFilters(type: YoutiPieSearchType.video),
        peopleAlsoWatched: false,
      );
      if (result != null) {
        for (final chunk in result.items) {
          for (final item in chunk.items.whereType<StreamInfoItem>()) {
            if (!BossArtist.matchesVideoTitle(item.title)) continue;
            if (!seen.add(item.id)) continue;
            videos.add(_BossVideo(id: item.id, title: item.title));
          }
        }
      }
    } catch (_) {}

    return videos;
  }

  String? _childText(XmlElement element, String localName) {
    for (final child in element.children.whereType<XmlElement>()) {
      if (child.name.local == localName) return child.innerText.trim();
    }
    return null;
  }

  bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

class _NotificationPick {
  const _NotificationPick({
    required this.title,
    required this.body,
    required this.payload,
    this.imagePath,
    this.imageUrl,
  });

  final String title;
  final String body;
  final String payload;
  final String? imagePath;
  final String? imageUrl;
}

class _BossVideo {
  const _BossVideo({required this.id, required this.title});

  final String id;
  final String title;
}
