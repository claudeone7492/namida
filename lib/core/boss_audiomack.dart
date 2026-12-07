import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Full-length Bossblingzs songs hosted on Audiomack.
///
/// Audiomack's public API returns a short-lived signed media URL. The catalog
/// stores stable song ids, and [resolveStreamUri] asks Audiomack for a fresh
/// URL every time playback starts so songs never fall back to a preview.
class BossAudiomack {
  const BossAudiomack._();

  static const String baseUrl = 'https://audiomack.com/';
  static const String _apiBase = 'https://api.audiomack.com';
  static const String _consumerKey = 'audiomack-web';
  static const String _consumerSecret = 'bd8a07e9f23fbe9d808646b730f89b8e';

  static const List<BossAudiomackSong> songs = [
    BossAudiomackSong(id: 79887778, title: 'Eziukwu', artist: 'BossblingZs', duration: 178, slug: 'eziukwu'),
    BossAudiomackSong(id: 79887711, title: 'Brother Man', artist: 'BossblingZs', duration: 190, slug: 'brother-man'),
    BossAudiomackSong(id: 79887644, title: 'WHY', artist: 'BossblingZs', duration: 229, slug: 'why'),
    BossAudiomackSong(id: 22309656, title: 'Never Gonna~Change~', artist: 'BossblingZs', duration: 212, slug: 'change'),
    BossAudiomackSong(id: 22241505, title: 'Help me Cry', artist: 'BossblingZs', duration: 213, slug: 'help-me-cry'),
    BossAudiomackSong(id: 22241087, title: 'Take my Heart', artist: 'Bossblingzs', duration: 186, slug: 'take-my-heart'),
    BossAudiomackSong(id: 21758231, title: 'Serious With You Now', artist: 'BossblingZs', duration: 185, slug: 'serious-with-you-now'),
    BossAudiomackSong(id: 20060696, title: 'BeTTer feat. Aj', artist: 'BossblingZs', duration: 192, slug: 'better-feat-aj'),
    BossAudiomackSong(id: 20060697, title: '~Suffocating~', artist: '💤Mikey🌀', duration: 192, slug: 'suffocating'),
    BossAudiomackSong(id: 20023978, title: '🅷🅴🅰🆁🆃 ft BossblingZs', artist: 'Mykon Sounds', duration: 203, slug: 'ft-boss'),
    BossAudiomackSong(id: 19966212, title: '🅾🅽 🅼🆈 🅾🆆🅽', artist: 'Mykon Sounds', duration: 277, slug: 'on-my-own'),
    BossAudiomackSong(id: 19670811, title: 'I miss You (ft BossblingZs)', artist: 'Tycappo', duration: 212, slug: 'i-miss-you-ft-bossblingzs'),
    BossAudiomackSong(id: 14738758, title: 'Orchestra', artist: 'BossblingZs', duration: 214, slug: 'orchestra'),
    BossAudiomackSong(id: 14738745, title: 'Simmer Down', artist: 'BossblingZs', duration: 202, slug: 'simmer-down'),
    BossAudiomackSong(id: 14738744, title: 'give me love', artist: 'BossblingZs', duration: 190, slug: 'give-me-love'),
    BossAudiomackSong(id: 12636369, title: 'Murdered', artist: 'BossblingZs', duration: 523, slug: 'murdered'),
    BossAudiomackSong(id: 12636362, title: 'Exam card', artist: 'BossblingZs ft Sole X', duration: 316, slug: 'exam-card'),
    BossAudiomackSong(id: 12181263, title: 'The Return', artist: 'BossblingZs', duration: 466, album: 'Boss', slug: 'the-return'),
    BossAudiomackSong(id: 11972340, title: 'LiFe LiNe', artist: 'BossblingZs', duration: 526, album: 'Boss', slug: 'life-line'),
    BossAudiomackSong(id: 11472954, title: 'BossblingZs chapter', artist: 'BossblingZs', duration: 421, album: 'Bos', slug: 'bossblingzs-chapter'),
    BossAudiomackSong(id: 11472955, title: 'BossblingZs cypher', artist: 'BossblingZs', duration: 417, album: 'Bos', slug: 'bossblingzs-cypher'),
    BossAudiomackSong(id: 11472958, title: 'Nation speaks', artist: 'BossblingZs', duration: 418, album: 'Bos', slug: 'nation-speaks'),
    BossAudiomackSong(id: 11472959, title: 'BossblingZs united', artist: 'BossblingZs', duration: 431, album: 'Bos', slug: 'bossblingzs-united'),
    BossAudiomackSong(id: 11472960, title: 'BossblingZs Cal', artist: 'BossblingZs', duration: 413, album: 'Bos', slug: 'bossblingzs-cal'),
    BossAudiomackSong(id: 11472961, title: 'BossblingZs Maniac', artist: 'BossblingZs', duration: 483, album: 'Bos', slug: 'bossblingzs-maniac'),
    BossAudiomackSong(id: 11472962, title: 'BossblingZs possible', artist: 'BossblingZs', duration: 257, album: 'Bos', slug: 'bossblingzs-possible'),
    BossAudiomackSong(id: 11472963, title: 'BossblingZs Action Boss', artist: 'BossblingZs', duration: 421, album: 'Bos', slug: 'bossblingzs-action-boss'),
    BossAudiomackSong(id: 11472972, title: 'BossblingZs Squad', artist: 'BossblingZs', duration: 462, album: 'Bos', slug: 'bossblingzs-squad'),
    BossAudiomackSong(id: 11472973, title: 'BossblingZs power', artist: 'BossblingZs', duration: 570, album: 'Bos', slug: 'bossblingzs-power'),
    BossAudiomackSong(id: 11472974, title: 'If', artist: 'BossblingZs', duration: 365, album: 'Bos', slug: 'if'),
    BossAudiomackSong(id: 94914883, title: 'Amina', artist: 'Jeamiyinx feat. Boy Splendor & Bossblingzs', duration: 214, slug: 'amina', uploader: 'Jeamiyinx'),
    BossAudiomackSong(id: 90282484, title: 'Your Waist', artist: 'Nelvani feat. Bossblingzs', duration: 163, slug: 'your-waist', uploader: 'nelvanimusic'),
  ];

  static String pathFor(BossAudiomackSong song) => '$baseUrl${song.uploader}/song/${song.slug}?boss_id=${song.id}';

  static bool isBossAudiomackPath(String path) => path.startsWith(baseUrl) && Uri.tryParse(path)?.queryParameters.containsKey('boss_id') == true;

  static int? idFromPath(String path) {
    final uri = Uri.tryParse(path);
    final id = int.tryParse(uri?.queryParameters['boss_id'] ?? '');
    return id ?? _songFromPath(path)?.id;
  }

  static BossAudiomackSong? _songFromPath(String path) {
    for (final song in songs) {
      if (path.startsWith('$baseUrl${song.uploader}/song/${song.slug}')) return song;
    }
    return null;
  }

  /// Resolves a fresh, full-length Audiomack media URL for [path].
  static Future<Uri?> resolveStreamUri(String path) async {
    final id = idFromPath(path);
    if (id == null) return null;
    final song = songs.firstWhere((e) => e.id == id, orElse: () => _songFromPath(path) ?? songs.first);
    final url = '$_apiBase/v1/music/play/$id';
    final query = <String, String>{
      'environment': 'desktop-web',
      'hq': 'true',
      'section': '/${song.uploader}/song/${song.slug}',
    };
    final response = await _signedGet(url, query);
    final signedUrl = response['signedUrl'];
    if (signedUrl is! String || signedUrl.isEmpty) return null;
    return Uri.tryParse(signedUrl);
  }

  static Future<Map<String, dynamic>> _signedGet(String url, Map<String, String> query) async {
    final params = <String, String>{
      ...query,
      'oauth_consumer_key': _consumerKey,
      'oauth_nonce': _nonce(),
      'oauth_signature_method': 'HMAC-SHA1',
      'oauth_timestamp': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
      'oauth_version': '1.0',
    };
    final encoded = <String, String>{for (final e in params.entries) _encode(e.key): _encode(e.value)};
    final keys = encoded.keys.toList()..sort();
    final normalized = keys.map((key) => '$key=${encoded[key]}').join('&');
    final base = 'GET&${_encode(url)}&${_encode(normalized)}';
    final key = '${_encode(_consumerSecret)}&';
    final signature = base64.encode(Hmac(sha1, utf8.encode(key)).convert(utf8.encode(base)).bytes);
    params['oauth_signature'] = signature;

    final uri = Uri.parse(url).replace(queryParameters: params);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0');
      final response = await request.close().timeout(const Duration(seconds: 15));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != HttpStatus.ok) return const {};
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } finally {
      client.close(force: true);
    }
  }

  static String _encode(String value) {
    return Uri.encodeComponent(value).replaceAll('!', '%21').replaceAll('*', '%2A').replaceAll("'", '%27').replaceAll('(', '%28').replaceAll(')', '%29');
  }

  static String _nonce() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }
}

class BossAudiomackSong {
  final int id;
  final String title;
  final String artist;
  final int duration;
  final String album;
  final String slug;
  final String uploader;

  const BossAudiomackSong({
    required this.id,
    required this.title,
    required this.artist,
    required this.duration,
    required this.slug,
    this.album = '',
    this.uploader = 'boss_blingzs',
  });
}
