import 'dart:io';
import 'dart:typed_data';

import 'package:namida/core/boss_catalog.dart';

/// Cover art for the notification-only Boss catalog.
///
/// These tracks never enter the library, so the indexer has no embedded art to
/// extract. The URL captured from each song page is the only artwork source the
/// player and the notifications can use.
abstract final class BossArtwork {
  static final Map<String, String> byPath = {
    for (final song in BossCatalog.songs)
      if (song.audiomackPath != null && song.artworkUrl != null) song.audiomackPath!: song.artworkUrl!,
  };

  static String? urlForPath(String path) => byPath[path];

  static Future<Uint8List?> fetch(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.userAgentHeader, 'Mozilla/5.0');
      final response = await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != HttpStatus.ok) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      final bytes = builder.takeBytes();
      return bytes.isEmpty ? null : bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
