class SourceTrack {
  const SourceTrack({required this.sourceId, required this.id, required this.title, this.artist, this.album, this.duration, this.artworkUrl, this.streamUrl});
  final String sourceId;
  final String id;
  final String title;
  final String? artist;
  final String? album;
  final Duration? duration;
  final String? artworkUrl;
  final String? streamUrl;
  String get displayName => artist == null ? title : '$artist - $title';
}

/// Implementations must not throw: return empty/null so one broken provider
/// cannot take a search down.
abstract class MusicSource {
  String get id;
  String get name;
  bool get enabled;
  Future<List<SourceTrack>> search(String query, {int limit = 20});
  Future<Uri?> resolveStream(SourceTrack track);
}
