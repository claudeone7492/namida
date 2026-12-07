import 'dart:convert';
import 'dart:io';

import 'scrobble_outbox.dart';

class ListenBrainzClient implements ScrobbleTarget {
  ListenBrainzClient({required this.token, this.userAgent = 'Boss/8.8.0'});
  final String token;
  final String userAgent;

  @override
  String get id => 'listenbrainz';
  @override
  bool get enabled => token.isNotEmpty;

  @override
  Future<bool> submit(ScrobbleEntry entry) => _post({
        'listen_type': 'single',
        'payload': [
          {
            'listened_at': entry.playedAt.millisecondsSinceEpoch ~/ 1000,
            'track_metadata': {
              'artist_name': entry.artist,
              'track_name': entry.title,
              if (entry.album != null) 'release_name': entry.album,
            },
          }
        ],
      });

  Future<void> playingNow({required String artist, required String title, String? album}) async {
    await _post({
      'listen_type': 'playing_now',
      'payload': [
        {
          'track_metadata': {
            'artist_name': artist,
            'track_name': title,
            if (album != null) 'release_name': album,
          }
        }
      ],
    });
  }

  Future<bool> _post(Map<String, dynamic> body) async {
    if (!enabled) return false;
    final client = HttpClient();
    try {
      final request = await client.postUrl(Uri.parse('https://api.listenbrainz.org/1/submit-listens'));
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Token $token')
        ..set(HttpHeaders.contentTypeHeader, 'application/json')
        ..set(HttpHeaders.userAgentHeader, userAgent);
      request.write(jsonEncode(body));
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode >= 200 && response.statusCode < 300;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
