import 'dart:convert';
import 'dart:io';

import 'source_provider.dart';

/// JioSaavn via the public saavn.dev API (search + highest-bitrate downloadUrl).
class JioSaavnSource implements MusicSource {
  JioSaavnSource({this.baseUrl = 'https://saavn.dev/api', this.timeout = const Duration(seconds: 8)});

  final String baseUrl;
  final Duration timeout;

  @override
  String get id => 'jiosaavn';
  @override
  String get name => 'JioSaavn';
  @override
  bool get enabled => true;

  Future<Map<String, dynamic>?> _getJson(String url) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(Uri.parse(url)).timeout(timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(timeout);
      final body = await response.transform(utf8.decoder).join().timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on Object {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<List<SourceTrack>> search(String query, {int limit = 20}) async {
    final json = await _getJson('$baseUrl/search/songs?query=${Uri.encodeQueryComponent(query)}&limit=$limit');
    final results = (json?['data'] as Map?)?['results'];
    if (results is! List) return const [];
    return results.whereType<Map>().map(_parse).whereType<SourceTrack>().toList();
  }

  SourceTrack? _parse(Map raw) {
    final id = raw['id']?.toString();
    final title = raw['name']?.toString();
    if (id == null || title == null) return null;
    String? artist;
    final artists = raw['artists'];
    if (artists is Map && artists['primary'] is List && (artists['primary'] as List).isNotEmpty) {
      final first = (artists['primary'] as List).first;
      if (first is Map) artist = first['name']?.toString();
    }
    String? artwork;
    final images = raw['image'];
    if (images is List && images.isNotEmpty) {
      final last = images.last;
      artwork = last is Map ? last['url']?.toString() : last?.toString();
    }
    final seconds = int.tryParse(raw['duration']?.toString() ?? '');
    return SourceTrack(
      sourceId: 'jiosaavn',
      id: id,
      title: _decode(title),
      artist: artist == null ? null : _decode(artist),
      album: raw['album'] is Map ? _decode((raw['album'] as Map)['name']?.toString() ?? '') : null,
      duration: seconds == null ? null : Duration(seconds: seconds),
      artworkUrl: artwork,
      streamUrl: _bestStream(raw['downloadUrl']),
    );
  }

  String? _bestStream(Object? downloadUrl) {
    if (downloadUrl is! List) return null;
    String? best;
    var bestRate = -1;
    for (final entry in downloadUrl) {
      if (entry is! Map) continue;
      final url = entry['url']?.toString();
      if (url == null || url.isEmpty) continue;
      final rate = int.tryParse(entry['quality']?.toString().replaceAll(RegExp(r'[^0-9]'), '') ?? '') ?? 0;
      if (rate > bestRate) {
        bestRate = rate;
        best = url;
      }
    }
    return best;
  }

  String _decode(String value) => value
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');

  @override
  Future<Uri?> resolveStream(SourceTrack track) async {
    if (track.streamUrl != null) return Uri.tryParse(track.streamUrl!);
    final json = await _getJson('$baseUrl/songs/${track.id}');
    final data = json?['data'];
    final first = data is List && data.isNotEmpty ? data.first : data;
    if (first is! Map) return null;
    final url = _bestStream(first['downloadUrl']);
    return url == null ? null : Uri.tryParse(url);
  }
}
