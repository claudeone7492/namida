import 'package:dart_extensions/dart_extensions.dart';

import 'package:namida/core/constants.dart';

/// Resolves missing title/artist metadata from the `Artist - Song` convention.
///
/// Local files are commonly named `Artist - Song` while embedded tags are empty
/// or only contain the song. Only missing/unknown values are replaced, so
/// explicit tags stay authoritative.
class TrackMetadataResolver {
  const TrackMetadataResolver._();

  /// Guards against treating a long sentence as an artist name.
  static const _maxArtistWords = 4;

  /// Words that usually describe a version, not a song title. Only applied to
  /// embedded titles, where `Song - Live` is far more likely than `Artist - Live`.
  static const _versionSuffixes = {
    'intro', 'outro', 'interlude', 'skit', 'bonus', 'live', 'remix', 'rmx',
    'acoustic', 'instrumental', 'demo', 'edit', 'version', 'extended', 'radio',
    'original', 'audio', 'lyrics', 'visualizer', 'official',
  };

  static ({String title, String artist}) resolve({
    required String title,
    required String artist,
    required String filename,
  }) {
    var resolvedTitle = _stripDates(title.trimAll());
    var resolvedArtist = artist.trimAll();
    String? filenameTitle;

    if (UnknownTags.isUnknownArtist(resolvedArtist)) {
      final fromTitle = parseArtistAndTitle(resolvedTitle);
      if (fromTitle != null) {
        resolvedArtist = fromTitle.artist;
        resolvedTitle = fromTitle.title;
      }
    }

    if (UnknownTags.isUnknownTitle(resolvedTitle) || UnknownTags.isUnknownArtist(resolvedArtist)) {
      final fromFilename = parseArtistAndTitle(filename, fromFilename: true);
      if (fromFilename != null) {
        if (UnknownTags.isUnknownTitle(resolvedTitle)) resolvedTitle = fromFilename.title;
        if (UnknownTags.isUnknownArtist(resolvedArtist)) resolvedArtist = fromFilename.artist;
      } else if (UnknownTags.isUnknownTitle(resolvedTitle)) {
        resolvedTitle = filenameTitle ??= cleanTitle(filename);
      }
    }

    if (!UnknownTags.isUnknownArtist(resolvedArtist)) {
      final stripped = stripArtistPrefix(resolvedTitle, resolvedArtist);
      if (stripped != null) resolvedTitle = stripped;
    }

    if (UnknownTags.isUnknownTitle(resolvedTitle)) resolvedTitle = filenameTitle ?? cleanTitle(filename);
    if (UnknownTags.isUnknownArtist(resolvedArtist)) resolvedArtist = UnknownTags.ARTIST;

    return (title: resolvedTitle, artist: resolvedArtist);
  }

  /// `Artist - Title` => `(title: 'Title', artist: 'Artist')`.
  ///
  /// Returns null when the text has no safe separator. A spaced dash is
  /// preferred so names such as `T-Pain - Buy U a Drank` keep their hyphen.
  static ({String title, String artist})? parseArtistAndTitle(String text, {bool fromFilename = false}) {
    final normalized = _normalizeForParsing(text);
    if (normalized.isEmpty) return null;

    final spaced = _splitOutsideBrackets(normalized, ' - ');
    if (spaced != null && spaced.length >= 2) {
      return _build(spaced.first, spaced.skip(1).join(' - '), fromFilename: fromFilename);
    }

    final compact = _splitOutsideBrackets(normalized, '-');
    if (compact != null && compact.length == 2) {
      final left = compact[0].trimAll();
      final right = compact[1].trimAll();
      // `T-Pain` and `Jay-Z` are names, not `artist - title`.
      if (left.length > 1 && right.length > 1) return _build(left, right, fromFilename: fromFilename);
    }

    return null;
  }

  static String cleanTitle(String text) {
    final normalized = _normalizeForParsing(text);
    final cleaned = _cleanPart(normalized);
    return cleaned.isEmpty ? normalized : cleaned;
  }

  static String? stripArtistPrefix(String title, String artist) {
    final text = title.trimAll();
    final name = artist.trimAll();
    if (text.isEmpty || name.isEmpty) return null;

    final lowerText = text.toLowerCase();
    final lowerName = name.toLowerCase();
    for (final separator in const [' - ', ' – ', ' — ', '-', ': ', ' | ']) {
      final prefix = '$lowerName$separator';
      if (lowerText.startsWith(prefix)) {
        final stripped = text.substring(name.length + separator.length).trimAll();
        if (stripped.isNotEmpty) return stripped;
      }
    }
    return null;
  }

  static ({String title, String artist})? _build(String artist, String title, {required bool fromFilename}) {
    final cleanedArtist = _cleanPart(artist);
    final cleanedTitle = _cleanPart(title);
    if (cleanedArtist.isEmpty || cleanedTitle.isEmpty) return null;
    if (cleanedArtist.split(' ').where((e) => e.isNotEmpty).length > _maxArtistWords) return null;
    if (!fromFilename && _versionSuffixes.contains(cleanedTitle.toLowerCase())) return null;
    return (title: cleanedTitle, artist: cleanedArtist);
  }

  static String _normalizeForParsing(String text) {
    var normalized = text.replaceAll('_', ' ').trimAll();
    // `01. Artist - Song`, `01 - Artist - Song`, `01) Artist - Song`.
    normalized = normalized.replaceFirst(RegExp(r'^\d{1,3}\s*[.\-)]\s*'), '').trimAll();
    return normalized.replaceAll(RegExp(r'[–—−‐‑]'), '-');
  }

  static String _cleanPart(String text) {
    final withoutBrackets = _stripBracketGroups(text, fallback: text.splitFirst('[').trimAll());
    return _stripDates(_stripParenGroups(withoutBrackets)).trimAll();
  }

  /// Removes calendar dates from a display title. Release dates belong in the
  /// year/date metadata fields, not in the song name.
  static String _stripDates(String text) {
    var result = text;
    for (final pattern in _datePatterns) {
      result = result.replaceAll(pattern, ' ').trimAll();
    }
    return result.isEmpty ? text : result;
  }

  static final _datePatterns = [
    RegExp(r'(?:^|\s)[-–—|]?\s*(?:19|20)\d{2}[-_./](?:0?[1-9]|1[0-2])[-_./](?:0?[1-9]|[12]\d|3[01])(?=\s|$)', caseSensitive: false),
    RegExp(r'(?:^|\s)[-–—|]?\s*(?:0?[1-9]|[12]\d|3[01])[-_./](?:0?[1-9]|1[0-2])[-_./](?:19|20)\d{2}(?=\s|$)', caseSensitive: false),
    RegExp(r'(?:^|\s)[-–—|]?\s*(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])(?=\s|$)', caseSensitive: false),
  ];

  /// `A - B 『C - D』` => `[A, B 『C - D』]`, null when [separator] is only inside brackets or missing.
  static List<String>? _splitOutsideBrackets(String text, String separator) {
    if (!text.contains(separator)) return null;
    List<String>? parts;
    int depth = 0;
    int partStart = 0;
    for (int i = 0; i < text.length; i++) {
      final codeUnit = text.codeUnitAt(i);
      final depthChange = _bracketsDepthChange[codeUnit];
      if (depthChange != null) {
        if (depth > 0 || depthChange > 0) depth += depthChange;
      } else if (depth == 0 && text.startsWith(separator, i)) {
        (parts ??= []).add(text.substring(partStart, i));
        partStart = i + separator.length;
        i = partStart - 1;
      }
    }
    if (parts == null) return null;
    parts.add(text.substring(partStart));
    return parts;
  }

  static final _bracketsDepthChange = <int, int>{
    for (final c in '([{（［｛「『【〔〈《〖〘'.codeUnits) c: 1,
    for (final c in ')]}）］｝」』】〕〉》〗〙'.codeUnits) c: -1,
  };

  static final _bracketGroupRegex = RegExp(r'\[[^\]]*\]');
  static final _parenGroupRegex = RegExp(r'\([^)]*\)');

  /// Groups that carry actual identity, ex: `(feat. X)`, `(Slowed Remix)`.
  static final _meaningfulParenGroupRegex = RegExp(
    r'\b(?:feat|ft|featuring|remix|rmx|remixed|mix|bootleg|mashup|cover|edit|flip|vip|acoustic|instrumental|version|sped|slowed|nightcore|reverb)\b',
    caseSensitive: false,
  );

  /// `[Group] Title [1080p]` => `Title`, keeps the middle when the name starts with a tag.
  static String _stripBracketGroups(String text, {required String fallback}) {
    if (!text.contains('[')) return text.trimAll();
    final stripped = text.replaceAll(_bracketGroupRegex, ' ').trimAll();
    return stripped.isEmpty ? fallback : stripped;
  }

  /// `Title (Official Video) (Remix)` => `Title (Remix)`.
  static String _stripParenGroups(String text) {
    if (!text.contains('(')) return text;
    final stripped = text.replaceAllMapped(_parenGroupRegex, (m) {
      final group = m[0]!;
      return _meaningfulParenGroupRegex.hasMatch(group) ? group : ' ';
    }).trimAll();
    return stripped.isEmpty ? text.trimAll() : stripped;
  }
}
