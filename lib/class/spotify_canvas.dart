import 'dart:convert';
import 'dart:io';

/// Resolves Spotify Canvas loop URLs. Canvas sits behind spclient and needs a
/// Spotify access token; BitChord obtains one from a hidden WebView login, Boss
/// takes a token from settings instead.
class SpotifyCanvas {
  SpotifyCanvas({required this.accessToken, this.timeout = const Duration(seconds: 8)});
  final String accessToken;
  final Duration timeout;

  bool get enabled => accessToken.isNotEmpty;

  Future<String?> resolve(String trackId) async {
    if (!enabled || trackId.isEmpty) return null;
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client
          .getUrl(Uri.parse('https://spclient.wg.spotify.com/canvaz-cache/v0/canvases?track_ids=$trackId'))
          .timeout(timeout);
      request.headers
        ..set(HttpHeaders.authorizationHeader, 'Bearer $accessToken')
        ..set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) return null;
      final body = await response.transform(utf8.decoder).join().timeout(timeout);
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;
      final canvases = decoded['canvases'];
      if (canvases is! List || canvases.isEmpty) return null;
      final first = canvases.first;
      if (first is! Map) return null;
      return first['canvas_url']?.toString() ?? first['url']?.toString();
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
