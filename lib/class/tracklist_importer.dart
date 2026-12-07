/// Parses track lists exported from other services (Spotify, Tidal, Deezer,
/// Amazon Music, Apple Music) or written by hand.
///
/// Supported inputs: CSV with `artist,title` or `title,artist`, `Artist - Title`
/// lines, M3U/M3U8 with `#EXTINF`, and bare titles.
class TrackListEntry {
  const TrackListEntry({required this.title, this.artist});

  final String title;
  final String? artist;

  @override
  String toString() => artist == null ? title : '$artist - $title';
}

abstract final class TrackListImporter {
  static List<TrackListEntry> parse(String text) {
    final entries = <TrackListEntry>[];
    final seen = <String>{};
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF:')) {
        final comma = line.indexOf(',');
        if (comma < 0 || comma == line.length - 1) continue;
        _add(entries, seen, _splitArtistTitle(line.substring(comma + 1)));
        continue;
      }
      if (line.startsWith('#') || line.toLowerCase() == 'title' || line.toLowerCase() == 'artist,title') {
        continue;
      }

      final cells = _csvCells(line);
      if (cells.length >= 2) {
        final first = cells[0], second = cells[1];
        // "artist,title" is the common export order; fall back when it looks reversed.
        if (_looksLikeHeaderPair(first, second)) continue;
        _add(entries, seen, TrackListEntry(title: second, artist: first));
        continue;
      }

      _add(entries, seen, _splitArtistTitle(cells.isEmpty ? line : cells.first));
    }
    return entries;
  }

  static bool _looksLikeHeaderPair(String a, String b) {
    final al = a.toLowerCase(), bl = b.toLowerCase();
    return (al == 'artist' && (bl == 'title' || bl == 'track' || bl == 'name')) ||
        (bl == 'artist' && (al == 'title' || al == 'track' || al == 'name'));
  }

  static void _add(List<TrackListEntry> entries, Set<String> seen, TrackListEntry entry) {
    final title = entry.title.trim();
    if (title.isEmpty) return;
    final key = '${entry.artist?.toLowerCase() ?? ''}|${title.toLowerCase()}';
    if (!seen.add(key)) return;
    entries.add(TrackListEntry(title: title, artist: entry.artist?.trim()));
  }

  static TrackListEntry _splitArtistTitle(String value) {
    final cleaned = value.replaceFirst(RegExp(r'^\d+[.)]\s*'), '').trim();
    final dash = cleaned.indexOf(' - ');
    if (dash <= 0) return TrackListEntry(title: cleaned);
    return TrackListEntry(
      artist: cleaned.substring(0, dash).trim(),
      title: cleaned.substring(dash + 3).trim(),
    );
  }

  static List<String> _csvCells(String line) {
    if (!line.contains(',')) return [line];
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
        cells.add(buffer.toString());
        buffer.clear();
      } else {
        buffer.write(c);
      }
    }
    cells.add(buffer.toString());
    return cells.map((c) => c.trim()).toList();
  }
}
