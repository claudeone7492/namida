import 'dart:convert';
import 'dart:io';

import 'source_provider.dart';

/// Remote source described by a JSON manifest:
/// {"id","name","api","resources":["search","stream"]}
class AddonManifest {
  const AddonManifest({required this.id, required this.name, required this.api, this.resources = const ['search', 'stream']});
  final String id;
  final String name;
  final String api;
  final List<String> resources;

  static AddonManifest? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    final name = raw['name']?.toString();
    final api = raw['api']?.toString();
    if (id == null || name == null || api == null || api.isEmpty) return null;
    final resources = raw['resources'];
    return AddonManifest(
      id: id,
      name: name,
      api: api.endsWith('/') ? api.substring(0, api.length - 1) : api,
      resources: resources is List ? resources.map((e) => e.toString()).toList() : const ['search', 'stream'],
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'api': api, 'resources': resources};
}

class AddonSource implements MusicSource {
  AddonSource(this.manifest, {this.timeout = const Duration(seconds: 8)});
  final AddonManifest manifest;
  final Duration timeout;

  @override
  String get id => 'addon:${manifest.id}';
  @override
  String get name => manifest.name;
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
    if (!manifest.resources.contains('search')) return const [];
    final json = await _getJson('${manifest.api}/search?q=${Uri.encodeQueryComponent(query)}&limit=$limit');
    final results = json?['results'];
    if (results is! List) return const [];
    return results.whereType<Map>().map((raw) {
      final id = raw['id']?.toString();
      final title = raw['title']?.toString() ?? raw['name']?.toString();
      if (id == null || title == null) return null;
      return SourceTrack(
        sourceId: this.id,
        id: id,
        title: title,
        artist: raw['artist']?.toString(),
        album: raw['album']?.toString(),
        artworkUrl: raw['artwork']?.toString(),
        streamUrl: raw['stream']?.toString() ?? raw['url']?.toString(),
      );
    }).whereType<SourceTrack>().toList();
  }

  @override
  Future<Uri?> resolveStream(SourceTrack track) async {
    if (track.streamUrl != null) return Uri.tryParse(track.streamUrl!);
    if (!manifest.resources.contains('stream')) return null;
    final json = await _getJson('${manifest.api}/stream?id=${Uri.encodeQueryComponent(track.id)}');
    final url = json?['url']?.toString() ?? json?['stream']?.toString();
    return url == null ? null : Uri.tryParse(url);
  }
}
