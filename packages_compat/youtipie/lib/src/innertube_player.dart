import 'dart:collection';

import 'package:youtube_explode_dart/src/reverse_engineering/challenges/js_challenge.dart' show BaseJSChallengeSolver, JSChallengeType;

import '../class/streams/audio_stream.dart';
import '../class/streams/audio_track.dart';
import '../class/streams/codec_info.dart';
import '../class/streams/video_stream.dart';
import '../class/streams/video_streams_result.dart' show StreamAttempt, StreamFailureKind;
import 'cipher_state.dart';
import 'client_health.dart';
import 'core/innertube_api.dart' show InnerTubeSession;
import 'innertube_client.dart';
import 'sabr/sabr_codec.dart';

/// Streams recovered straight from the InnerTube `player` endpoint.
class InnerTubeStreams {
  const InnerTubeStreams({
    required this.videoId,
    required this.client,
    this.audio = const [],
    this.video = const [],
    this.mixed = const [],
    this.hlsManifestUrl,
    this.dashManifestUrl,
    this.playability = PlayabilityStatus.ok,
    this.expiresAt,
    this.cipheredFormats = 0,
    this.isLive = false,
    this.liveStart,
    this.liveEnd,
  });

  final String videoId;
  final InnerTubeClient client;
  final List<AudioStream> audio;
  final List<VideoStream> video;
  final List<VideoStream> mixed;
  final String? hlsManifestUrl, dashManifestUrl;
  final PlayabilityStatus playability;
  final DateTime? expiresAt;

  /// Formats that stayed locked behind `signatureCipher` because no JS solver
  /// was available. Zero once the solver is installed.
  final int cipheredFormats;

  /// Live broadcasts report no `lengthSeconds`; DVR availability is derived
  /// from the broadcast window when the microformat exposes it.
  final bool isLive;
  final DateTime? liveStart, liveEnd;

  Duration? get dvrWindow =>
      liveStart == null || liveEnd == null ? null : liveEnd!.difference(liveStart!);

  bool get hasStreams => audio.isNotEmpty || video.isNotEmpty || mixed.isNotEmpty;

  bool get isExpired => expiresAt != null && DateTime.now().isAfter(expiresAt!.subtract(const Duration(minutes: 5)));
}

/// A single entry of `streamingData.formats` / `adaptiveFormats`, before the
/// signature and `n` parameters are resolved.
class _RawFormat {
  const _RawFormat(this.raw, {required this.muxed});

  final Map raw;
  final bool muxed;

  String? get directUrl => raw['url'] as String?;

  String get mimeType => '${raw['mimeType'] ?? ''}';

  String get codecs => '${raw['codecs'] ?? ''}';

  /// `signatureCipher`/`cipher` is a query string carrying `s`, `sp` and the
  /// real URL. It only becomes playable after the player JS transforms `s`.
  Map<String, String>? get cipherParams {
    final raw = this.raw['signatureCipher'] ?? this.raw['cipher'];
    if (raw is! String || raw.isEmpty) return null;
    try {
      return Uri.splitQueryString(raw);
    } catch (_) {
      return null;
    }
  }

  String? get nParam {
    final url = directUrl;
    if (url == null) return null;
    final n = Uri.tryParse(url)?.queryParameters['n'];
    return (n == null || n.isEmpty) ? null : n;
  }
}

/// Resolves playable streams without touching the watch page.
///
/// The watch page is what YouTube bot-checks hardest, so every request here
/// goes to `youtubei/v1/player` and rotates through client identities until one
/// answers with `streamingData`. Signature ciphers and `n` throttling are handed
/// to the injected JS solver.
class InnerTubePlayer {
  InnerTubePlayer._();

  static const _maxCacheEntries = 64;
  static const _cacheTtl = Duration(hours: 2);
  static const _totalBudget = Duration(seconds: 15);
  static const _perRequestTimeout = Duration(seconds: 7);

  static final _cache = LinkedHashMap<String, ({InnerTubeStreams streams, DateTime at})>();

  static BaseJSChallengeSolver? _solver;

  /// Set by [enableSabr]; turns a SABR-only player response into a loopback URL.
  static Future<String?> Function(SabrBootstrap bootstrap)? sabrUrlProvider;

  static void configureSolver(BaseJSChallengeSolver? solver) {
    _solver = solver;
    CipherState.solverInstalled = solver == null ? BaseSolverFlag.none : BaseSolverFlag.installed;
  }

  static InnerTubeStreams? cached(String videoId) {
    final hit = _cache.remove(videoId);
    if (hit == null) return null;
    if (DateTime.now().difference(hit.at) > _cacheTtl || hit.streams.isExpired) return null;
    _cache[videoId] = hit;
    return hit.streams;
  }

  static void forget(String videoId) => _cache.remove(videoId);

  static void clearCache() => _cache.clear();

  static void _store(InnerTubeStreams streams) {
    _cache.remove(streams.videoId);
    _cache[streams.videoId] = (streams: streams, at: DateTime.now());
    while (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Returns the first client answer that carries usable streams. When no
  /// client succeeds, the most informative failure is returned (never null)
  /// so callers can surface the actual reason instead of a generic error.
  static Future<InnerTubeStreams> resolve(
    String videoId, {
    InnerTubeClient? preferred,
    VideoContentKind contentKind = VideoContentKind.general,
    int maxAttempts = 6,
  }) async {
    final hit = cached(videoId);
    if (hit != null) return hit;

    lastAttempts = <StreamAttempt>[];

    final deadline = DateTime.now().add(_totalBudget);
    var kind = contentKind;
    var order = ClientHealth.order(preferred: preferred, preferredNames: ClientSelection.preferredNames(kind));

    InnerTubeStreams? lastFailure;
    var attempts = 0;
    final tried = <String>{};
    while (true) {
      if (DateTime.now().isAfter(deadline) || attempts >= maxAttempts) break;
      InnerTubeClient? client;
      for (final candidate in order) {
        if (tried.add(candidate.name)) {
          client = candidate;
          break;
        }
      }
      if (client == null) break;
      attempts++;
      final body = {
        'videoId': videoId,
        'contentCheckOk': true,
        'racyCheckOk': true,
        'playbackContext': {
          'contentPlaybackContext': {'html5Preference': 'HTML5_PREF_WANTS'},
        },
        ...await InnerTubeHttp.integrityDimensions(videoId, client),
      };

      var response = await InnerTubeHttp.post(
        client,
        'player',
        body,
        timeout: _perRequestTimeout,
        headers: InnerTubeSession.headers(auth: false),
      );

      if (!response.isOk) {
        lastAttempts.add(StreamAttempt(client.id, StreamFailureKind.http, detail: 'HTTP ${response.statusCode}'));
        ClientHealth.recordFailure(client, _httpFailure(response.statusCode));
        lastFailure ??= InnerTubeStreams(
          videoId: videoId,
          client: client,
          playability: PlayabilityStatus('HTTP_${response.statusCode}', _httpFailure(response.statusCode), response.error),
        );
        continue;
      }

      var parsed = await _parse(videoId, client, response.json as Map);

      // The first answer already says what the video is; aim the remaining
      // attempts at the client family that matches.
      final hinted = _contentHint(response.json as Map);
      if (hinted != null && hinted != kind) {
        kind = hinted;
        order = ClientHealth.order(preferred: preferred, preferredNames: ClientSelection.preferredNames(kind));
      }

      // Age gates and "sign in to confirm" answers are only fixed by cookies.
      if (!parsed.hasStreams && _requiresAuth(parsed.playability.failure) && InnerTubeSession.isSignedIn) {
        final authed = await InnerTubeHttp.post(
          client,
          'player',
          body,
          timeout: _perRequestTimeout,
          headers: InnerTubeSession.headers(auth: true),
        );
        if (authed.isOk) parsed = await _parse(videoId, client, authed.json as Map);
      }

      if (parsed.hasStreams) {
        ClientHealth.recordSuccess(client);
        _store(parsed);
        return parsed;
      }
      lastAttempts.add(StreamAttempt(
        client.id,
        _kindOf(parsed.playability.failure),
        detail: parsed.playability.reason,
      ));
      ClientHealth.recordFailure(client, parsed.playability.failure);
      if (lastFailure == null || parsed.playability.failure != PlayabilityFailure.unknown) {
        lastFailure = parsed;
      }
    }

    return lastFailure ??
        InnerTubeStreams(
          videoId: videoId,
          client: order.first,
          playability: const PlayabilityStatus('UNKNOWN', PlayabilityFailure.unknown, 'no client answered'),
        );
  }

  /// Client answers from the most recent [resolve], oldest first.
  static List<StreamAttempt> lastAttempts = const [];

  static StreamFailureKind _kindOf(PlayabilityFailure failure) => switch (failure) {
        PlayabilityFailure.none => StreamFailureKind.noStreams,
        PlayabilityFailure.botCheck => StreamFailureKind.botCheck,
        PlayabilityFailure.ageRestricted => StreamFailureKind.ageRestricted,
        PlayabilityFailure.loginRequired => StreamFailureKind.loginRequired,
        PlayabilityFailure.geoBlocked => StreamFailureKind.geoBlocked,
        PlayabilityFailure.rateLimited => StreamFailureKind.http,
        PlayabilityFailure.unavailable => StreamFailureKind.unavailable,
        PlayabilityFailure.unsupported => StreamFailureKind.unavailable,
        PlayabilityFailure.unknown => StreamFailureKind.unknown,
      };

  static VideoContentKind? _contentHint(Map json) {
    final details = json['videoDetails'];
    if (details is! Map) return null;
    if (details['isLiveContent'] == true) return VideoContentKind.live;
    if (details['musicVideoType'] != null) return VideoContentKind.music;
    return null;
  }

  static bool _requiresAuth(PlayabilityFailure failure) =>
      failure == PlayabilityFailure.loginRequired || failure == PlayabilityFailure.ageRestricted;

  static PlayabilityFailure _httpFailure(int statusCode) => switch (statusCode) {
        403 || 429 => PlayabilityFailure.botCheck,
        401 => PlayabilityFailure.loginRequired,
        410 || 404 => PlayabilityFailure.unavailable,
        _ => PlayabilityFailure.unknown,
      };

  /// Drops the cached answer so the next [resolve] re-runs the client rotation
  /// (used when a URL expires or playback fails with 403).
  static Future<InnerTubeStreams> refresh(
    String videoId, {
    InnerTubeClient? preferred,
    VideoContentKind contentKind = VideoContentKind.general,
  }) {
    forget(videoId);
    return resolve(videoId, preferred: preferred, contentKind: contentKind);
  }

  static Future<InnerTubeStreams> _parse(String videoId, InnerTubeClient client, Map json) async {
    final playability = PlayabilityStatus.fromJson(json['playabilityStatus']);
    final streaming = json['streamingData'];
    if (streaming is! Map) {
      return InnerTubeStreams(videoId: videoId, client: client, playability: playability);
    }

    final raws = <_RawFormat>[
      for (final format in (streaming['formats'] is List ? streaming['formats'] as List : const []))
        if (format is Map) _RawFormat(format, muxed: true),
      for (final format in (streaming['adaptiveFormats'] is List ? streaming['adaptiveFormats'] as List : const []))
        if (format is Map) _RawFormat(format, muxed: false),
    ];

    final signatures = await _solveSignatures(json, raws);
    final solvedN = signatures.n;

    final audio = <AudioStream>[];
    final video = <VideoStream>[];
    final mixed = <VideoStream>[];
    var locked = 0;

    for (final raw in raws) {
      final url = _resolveUrl(raw, signatures.sig, solvedN);
      if (url == null) {
        locked++;
        continue;
      }
      final itag = int.tryParse('${raw.raw['itag']}') ?? 0;
      final codecInfo = _codecInfo(raw.mimeType, raw.codecs, muxed: raw.muxed);
      final bitrate = int.tryParse('${raw.raw['bitrate']}') ?? 0;
      final size = int.tryParse('${raw.raw['contentLength']}') ?? 0;
      final lastModified = int.tryParse('${raw.raw['lastModified']}');
      final durationMs = int.tryParse('${raw.raw['approxDurationMs']}');
      final duration = durationMs == null ? null : Duration(milliseconds: durationMs);
      final averageBitrate = int.tryParse('${raw.raw['averageBitrate']}');

      if (raw.mimeType.startsWith('audio/')) {
        audio.add(
          AudioStream(
            itag: itag,
            codecInfo: codecInfo,
            bitrate: bitrate,
            sizeInBytes: size,
            quality: _audioQuality('${raw.raw['audioQuality'] ?? ''}'),
            lastModified: lastModified == null ? null : DateTime.fromMillisecondsSinceEpoch(lastModified ~/ 1000),
            averageBitrate: averageBitrate,
            duration: duration,
            url: url,
            audioTrack: _audioTrack(raw.raw['audioTrack']),
          ),
        );
        continue;
      }

      final stream = VideoStream(
        itag: itag,
        codecInfo: codecInfo,
        bitrate: bitrate,
        sizeInBytes: size,
        quality: '${raw.raw['quality'] ?? raw.raw['qualityLabel'] ?? ''}',
        lastModified: lastModified == null ? null : DateTime.fromMillisecondsSinceEpoch(lastModified ~/ 1000),
        averageBitrate: averageBitrate,
        duration: duration,
        url: url,
        width: int.tryParse('${raw.raw['width']}') ?? 0,
        height: int.tryParse('${raw.raw['height']}') ?? 0,
        fps: int.tryParse('${raw.raw['fps']}') ?? 0,
        qualityLabel: '${raw.raw['qualityLabel'] ?? raw.raw['quality'] ?? ''}',
      );
      (raw.muxed ? mixed : video).add(stream);
    }

    if (audio.isEmpty) {
      final sabrAudio = await _sabrAudio(json, client);
      if (sabrAudio != null) audio.add(sabrAudio);
    }

    final urls = [...audio.map((s) => s.url), ...video.map((s) => s.url), ...mixed.map((s) => s.url)];
    final details = json['videoDetails'];
    final microformat = json['microformat']?['playerMicroformatRenderer'];
    final broadcast = microformat is Map ? microformat['liveBroadcastDetails'] : null;
    DateTime? parseStamp(Object? value) =>
        value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

    CipherState.sawCipheredFormats = locked > 0;
    final sts = json['sts'];
    if (sts is int) CipherState.lastSignatureTimestamp = sts;

    return InnerTubeStreams(
      videoId: videoId,
      client: client,
      audio: audio,
      video: video,
      mixed: mixed,
      hlsManifestUrl: streaming['hlsManifestUrl'] as String?,
      dashManifestUrl: streaming['dashManifestUrl'] as String?,
      playability: playability,
      expiresAt: _expiry(urls),
      cipheredFormats: locked,
      isLive: details is Map && details['isLiveContent'] == true,
      liveStart: broadcast is Map ? parseStamp(broadcast['startTimestamp']) : null,
      liveEnd: broadcast is Map ? parseStamp(broadcast['endTimestamp']) : null,
    );
  }

  static Future<AudioStream?> _sabrAudio(Map json, InnerTubeClient client) async {
    final provider = sabrUrlProvider;
    if (provider == null) return null;
    final bootstrap = SabrBootstrap.fromPlayerResponse(
      json,
      clientName: int.tryParse(client.nameId) ?? 0,
      clientVersion: client.version,
      userAgent: client.userAgent,
      origin: 'https://www.youtube.com',
    );
    if (bootstrap == null) return null;
    final url = await provider(bootstrap);
    if (url == null) return null;
    final container = bootstrap.mimeType.split('/').last;
    return AudioStream(
      itag: bootstrap.audioFormat.itag,
      codecInfo: CodecInfo(isAudio: true, container: container, codec: ''),
      bitrate: 0,
      sizeInBytes: bootstrap.contentLengthBytes ?? 0,
      quality: 'sabr',
      url: url,
      audioTrack: bootstrap.audioTrackId == null ? null : AudioTrack(id: bootstrap.audioTrackId),
    );
  }

  /// Runs the player JS over every cipher and `n` value in one batch.
  static Future<({Map<String, String?> sig, Map<String, String?> n})> _solveSignatures(Map json, List<_RawFormat> raws) async {
    final solver = _solver;
    final playerUrl = _playerUrl(json);
    CipherState.lastPlayerUrl = playerUrl ?? CipherState.lastPlayerUrl;
    if (solver == null || playerUrl == null) {
      CipherState.lastSolveFailed = true;
      return (sig: const <String, String?>{}, n: const <String, String?>{});
    }

    final ciphers = <String>{};
    final ns = <String>{};
    for (final raw in raws) {
      final cipher = raw.cipherParams;
      if (raw.directUrl == null && cipher != null) {
        final s = cipher['s'];
        if (s != null && s.isNotEmpty) ciphers.add(s);
      }
      final n = raw.nParam;
      if (n != null) ns.add(n);
    }
    if (ciphers.isEmpty && ns.isEmpty) return (sig: const <String, String?>{}, n: const <String, String?>{});

    try {
      final solved = await solver.solveBulk(playerUrl, {
        if (ciphers.isNotEmpty) JSChallengeType.sig: ciphers.toList(),
        if (ns.isNotEmpty) JSChallengeType.n: ns.toList(),
      });
      CipherState.lastSolveFailed = false;
      return (
        sig: {for (final cipher in ciphers) cipher: solved[cipher]},
        n: {for (final value in ns) value: solved[value]},
      );
    } catch (_) {
      CipherState.lastSolveFailed = true;
      return (sig: const <String, String?>{}, n: const <String, String?>{});
    }
  }

  static String? _playerUrl(Map json) {
    final assets = json['assets'];
    if (assets is Map) {
      final js = assets['js'];
      if (js is String && js.isNotEmpty) return js;
    }
    return null;
  }

  static String? _resolveUrl(_RawFormat raw, Map<String, String?> sigs, Map<String, String?> ns) {
    final direct = raw.directUrl;
    if (direct != null) {
      final n = raw.nParam;
      final solved = n == null ? null : ns[n];
      return solved == null ? direct : _setQueryParam(direct, 'n', solved);
    }

    final cipher = raw.cipherParams;
    if (cipher == null) return null;
    final base = cipher['url'];
    final s = cipher['s'];
    if (base == null || s == null) return null;
    final signature = sigs[s];
    if (signature == null) return null;
    final param = cipher['sp'] ?? 'signature';
    return _setQueryParam(base, param, signature);
  }

  /// Rewrites a single query parameter without re-encoding the rest of the URL
  /// (the `sig`/`n` values must survive byte-for-byte).
  static String _setQueryParam(String url, String key, String value) {
    final pattern = RegExp('([?&])$key=[^&]*');
    if (pattern.hasMatch(url)) return url.replaceAllMapped(pattern, (match) => '${match[1]}$key=$value');
    return '$url${url.contains('?') ? '&' : '?'}$key=$value';
  }

  static CodecInfo _codecInfo(String mimeType, String codecs, {required bool muxed}) {
    final container = mimeType.split('/').last.split(';').first.trim();
    // Some player responses fold the codec into the mime type
    // (`audio/mp4; codecs="mp4a.40.2"`) and omit the separate `codecs` field.
    final fromMime = RegExp(r'codecs="?([^";]+)"?').firstMatch(mimeType)?.group(1) ?? '';
    final codec = (codecs.isEmpty ? fromMime : codecs).split(',').first.trim();
    return CodecInfo(
      isAudio: mimeType.startsWith('audio/'),
      container: container,
      codec: codec,
      embeddedAudioInfo: muxed ? const EmbeddedAudioInfo(48000) : null,
    );
  }

  static String _audioQuality(String raw) {
    const prefix = 'AUDIO_QUALITY_';
    final value = raw.startsWith(prefix) ? raw.substring(prefix.length) : raw;
    return value.toLowerCase();
  }

  static AudioTrack? _audioTrack(Object? raw) {
    if (raw is! Map) return null;
    return AudioTrack(
      displayName: raw['displayName'] as String?,
      id: raw['id'] as String?,
      isDefault: raw['audioIsDefault'] as bool?,
    );
  }

  static DateTime? _expiry(List<String?> urls) {
    for (final url in urls) {
      if (url == null) continue;
      final expire = int.tryParse(Uri.tryParse(url)?.queryParameters['expire'] ?? '');
      if (expire != null) return DateTime.fromMillisecondsSinceEpoch(expire * 1000);
    }
    return null;
  }
}
