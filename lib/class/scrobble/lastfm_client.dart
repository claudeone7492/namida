import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'scrobble_outbox.dart';

/// Last.fm desktop-auth scrobbler (api key + secret + session key).
class LastFmClient implements ScrobbleTarget {
  LastFmClient({required this.apiKey, required this.apiSecret, required this.sessionKey, this.userAgent = 'Boss/8.8.0'});
  final String apiKey;
  final String apiSecret;
  final String sessionKey;
  final String userAgent;

  @override
  String get id => 'lastfm';
  @override
  bool get enabled => apiKey.isNotEmpty && apiSecret.isNotEmpty && sessionKey.isNotEmpty;

  @override
  Future<bool> submit(ScrobbleEntry entry) => _post({
        'method': 'track.scrobble',
        'artist': entry.artist,
        'track': entry.title,
        if (entry.album != null) 'album': entry.album!,
        if (entry.duration != null) 'duration': '${entry.duration!.inSeconds}',
        'timestamp': '${entry.playedAt.millisecondsSinceEpoch ~/ 1000}',
      });

  Future<bool> updateNowPlaying({required String artist, required String title, String? album, Duration? duration}) => _post({
        'method': 'track.updateNowPlaying',
        'artist': artist,
        'track': title,
        if (album != null) 'album': album,
        if (duration != null) 'duration': '${duration.inSeconds}',
      });

  Future<bool> _post(Map<String, String> params) async {
    if (!enabled) return false;
    final signed = <String, String>{
      ...params,
      'api_key': apiKey,
      'sk': sessionKey,
      'format': 'json',
    };
    final keys = signed.keys.toList()..sort();
    final base = keys.map((k) => '$k${signed[k]}').join();
    signed['api_sig'] = md5.convert(utf8.encode('$base$apiSecret')).toString();

    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('https://ws.audioscrobbler.com/2.0/'));
      request.headers
        ..set(HttpHeaders.contentTypeHeader, 'application/x-www-form-urlencoded')
        ..set(HttpHeaders.userAgentHeader, userAgent);
      request.write(Uri(queryParameters: signed).query);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) return false;
      final decoded = jsonDecode(body);
      return decoded is Map && !decoded.containsKey('error');
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
