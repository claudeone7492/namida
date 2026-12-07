import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:namida/class/track.dart';
import 'package:namida/controller/indexer_controller.dart';
import 'package:namida/controller/notification_controller.dart';
import 'package:namida/core/boss_artwork.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/constants.dart';

/// Watches the artist's Audiomack profile and YouTube feeds for releases that
/// are not in the bundled catalog, and posts an immediate release notification
/// for each new one. The six scheduled daily slots stay untouched: a drop is
/// delivered as soon as it is seen, not queued behind the daily rotation.
class BossReleaseWatcher {
  static final BossReleaseWatcher inst = BossReleaseWatcher._();

  BossReleaseWatcher._();

  static const _checkInterval = Duration(hours: 3);
  static const _requestTimeout = Duration(seconds: 15);

  Timer? _timer;
  bool _checking = false;

  Future<void> start() async {
    if (_timer != null) return;
    unawaited(check());
    _timer = Timer.periodic(_checkInterval, (_) => unawaited(check()));
  }

  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      final known = await _loadKnown();
      // The first run only records what already exists, so installing the app
      // does not fire a notification for every song in the back catalogue.
      final firstRun = known.isEmpty;
      final discovered = <_Release>[
        ...await _fetchAudiomack(known),
        ...await _fetchYouTube(known),
      ];
      for (final release in discovered) {
        known.add(release.key);
        _register(release);
        if (!firstRun) await _notify(release);
      }
      await _saveKnown(known);
    } catch (_) {
    } finally {
      _checking = false;
    }
  }

  Future<List<_Release>> _fetchAudiomack(Set<String> known) async {
    final html = await _get('https://audiomack.com/${Branding.featuredArtistAudiomackUser}');
    if (html == null) return const [];
    final normalized = html.replaceAll(r'\"', '"');
    final slugs = RegExp(RegExp.escape(Branding.featuredArtistAudiomackUser) + r'/song/([a-z0-9-]+)')
        .allMatches(normalized)
        .map((m) => m.group(1)!)
        .toSet();
    final releases = <_Release>[];
    for (final slug in slugs) {
      final key = 'am:$slug';
      if (known.contains(key)) continue;
      final page = await _get('https://audiomack.com/${Branding.featuredArtistAudiomackUser}/song/$slug');
      if (page == null) continue;
      final normalized = page.replaceAll(r'\"', '"');
      final music = RegExp(r'"music":\{"id":"(\d+)","title":"((?:[^"\\]|\\.)*)","image":"([^"]*)"').firstMatch(normalized);
      if (music == null) continue;
      final id = music.group(1)!;
      final title = _unescape(music.group(2)!);
      final art = music.group(3)!.replaceAll(r'\/', '/');
      releases.add(
        _Release(
          key: key,
          path: 'https://audiomack.com/${Branding.featuredArtistAudiomackUser}/song/$slug?boss_id=$id',
          title: title,
          artist: Branding.featuredArtistDisplayName,
          artUrl: art,
          isVideo: false,
        ),
      );
    }
    return releases;
  }

  Future<List<_Release>> _fetchYouTube(Set<String> known) async {
    final releases = <_Release>[];
    for (final channelId in Branding.featuredArtistYoutubeChannelIds) {
      final xml = await _get('${Branding.youtubeChannelFeedUrl}$channelId');
      if (xml == null) continue;
      for (final entry in xml.split('<entry>').skip(1)) {
        final video = RegExp(r'<yt:videoId>([^<]+)</yt:videoId>').firstMatch(entry);
        if (video == null) continue;
        final id = video.group(1)!;
        final key = 'yt:$id';
        if (known.contains(key)) continue;
        final title = RegExp(r'<title>([^<]*)</title>').firstMatch(entry)?.group(1) ?? Branding.featuredArtistDisplayName;
        releases.add(
          _Release(
            key: key,
            path: id,
            title: _unescape(title),
            artist: Branding.featuredArtistDisplayName,
            artUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
            isVideo: true,
          ),
        );
      }
    }
    return releases;
  }

  void _register(_Release release) {
    if (release.isVideo) return;
    final existing = Indexer.inst.externalTracksMappedByPath[release.path];
    if (existing != null) return;
    Indexer.inst.externalTracksMappedByPath[release.path] = kDummyExtendedTrack.copyWith(
      title: release.title,
      originalArtist: release.artist,
      artistsList: [release.artist],
      albumArtist: release.artist,
      albumArtistsList: [release.artist],
      path: release.path,
      format: 'Audiomack',
      hasNoEmbeddedArtwork: true,
      generatePathHash: false,
    );
    if (release.artUrl != null) BossArtwork.byPath[release.path] = release.artUrl!;
  }

  Future<void> _notify(_Release release) async {
    final payload = '${Branding.dailyNotificationPayloadPrefix}'
        '${jsonEncode({
          'k': release.isVideo ? 'yt' : 'track',
          'v': release.path,
          't': release.title,
          'a': release.artist,
          if (release.artUrl != null) 'art': release.artUrl,
        })}';
    await NotificationManager.showBossReleaseNotification(
      id: Branding.bossReleaseFirstId + (DateTime.now().millisecondsSinceEpoch ~/ 1000) % 800,
      title: 'New release',
      body: '"${release.title}" - ${release.artist}',
      payload: payload,
      imageUrl: release.artUrl,
    );
  }

  static final _knownFile = File('${AppDirs.USER_DATA}/boss_releases.json');

  Future<Set<String>> _loadKnown() async {
    try {
      final text = await _knownFile.readAsString();
      final decoded = jsonDecode(text);
      if (decoded is List) return decoded.whereType<String>().toSet();
    } catch (_) {}
    return <String>{};
  }

  Future<void> _saveKnown(Set<String> known) async {
    try {
      await _knownFile.parent.create(recursive: true);
      await _knownFile.writeAsString(jsonEncode(known.toList()), flush: true);
    } catch (_) {}
  }

  Future<String?> _get(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0');
      final response = await request.close().timeout(_requestTimeout);
      if (response.statusCode != HttpStatus.ok) return null;
      return await response.transform(utf8.decoder).join().timeout(_requestTimeout);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String _unescape(String value) {
    return value
        .replaceAll(r'\"', '"')
        .replaceAll(r'\/', '/')
        .replaceAll(r'\u0026', '&')
        .replaceAll(r'\n', ' ');
  }
}

class _Release {
  const _Release({
    required this.key,
    required this.path,
    required this.title,
    required this.artist,
    required this.artUrl,
    required this.isVideo,
  });

  final String key;
  final String path;
  final String title;
  final String artist;
  final String? artUrl;
  final bool isVideo;
}
