import 'dart:convert';

import 'tracklist_importer.dart';

/// Reads Spotify's privacy-export StreamingHistory JSON and Exportify CSVs.
abstract final class SpotifyImport {
  static List<TrackListEntry> fromStreamingHistory(String json) {
    final decoded = jsonDecode(json);
    if (decoded is! List) return const [];
    final seen = <String>{};
    final entries = <TrackListEntry>[];
    for (final raw in decoded) {
      if (raw is! Map) continue;
      final title = raw['trackName']?.toString();
      final artist = raw['artistName']?.toString();
      if (title == null || title.isEmpty) continue;
      final key = '${artist ?? ''}|${title.toLowerCase()}';
      if (!seen.add(key)) continue;
      entries.add(TrackListEntry(title: title, artist: artist));
    }
    return entries;
  }

  static List<TrackListEntry> fromPlaylistCsv(String csv) {
    final lines = csv.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return const [];
    final header = lines.first.split(',').map((h) => h.trim().replaceAll('"', '').toLowerCase()).toList();
    final titleIndex = header.indexWhere((h) => h == 'track name' || h == 'title');
    final artistIndex = header.indexWhere((h) => h == 'artist name(s)' || h == 'artist name' || h == 'artist');
    if (titleIndex < 0) return TrackListImporter.parse(csv);

    final entries = <TrackListEntry>[];
    final seen = <String>{};
    for (final line in lines.skip(1)) {
      final cells = _cells(line);
      if (titleIndex >= cells.length) continue;
      final title = cells[titleIndex];
      final artist = artistIndex >= 0 && artistIndex < cells.length ? cells[artistIndex] : null;
      if (title.isEmpty) continue;
      final key = '${artist ?? ''}|${title.toLowerCase()}';
      if (!seen.add(key)) continue;
      entries.add(TrackListEntry(title: title, artist: artist));
    }
    return entries;
  }

  static List<String> _cells(String line) {
    final cells = <String>[];
    final buffer = StringBuffer();
    var quoted = false;
    for (var i = 0; i < line.length; i++) {
      final c = line[i];
      if (c == '"') {
        if (quoted && i + 1 < line.length && line[i + 1] == '"') {
          buffer.write('"');
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (c == ',' && !quoted) {
        cells.add(buffer.toString().trim());
        buffer.clear();
      } else {
        buffer.write(c);
      }
    }
    cells.add(buffer.toString().trim());
    return cells;
  }
}
