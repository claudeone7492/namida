import 'dart:convert';
import 'dart:io';

class ScrobbleEntry {
  const ScrobbleEntry({required this.artist, required this.title, this.album, this.duration, required this.playedAt});
  final String artist;
  final String title;
  final String? album;
  final Duration? duration;
  final DateTime playedAt;

  Map<String, dynamic> toJson() => {
        'artist': artist,
        'title': title,
        'album': album,
        'duration': duration?.inSeconds,
        'playedAt': playedAt.millisecondsSinceEpoch,
      };

  static ScrobbleEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final artist = raw['artist']?.toString();
    final title = raw['title']?.toString();
    final playedAt = raw['playedAt'];
    if (artist == null || title == null || playedAt is! int) return null;
    final duration = raw['duration'];
    return ScrobbleEntry(
      artist: artist,
      title: title,
      album: raw['album']?.toString(),
      duration: duration is int ? Duration(seconds: duration) : null,
      playedAt: DateTime.fromMillisecondsSinceEpoch(playedAt),
    );
  }
}

abstract class ScrobbleTarget {
  String get id;
  bool get enabled;

  /// False means "keep it queued and retry later".
  Future<bool> submit(ScrobbleEntry entry);
}

/// Durable queue in front of the scrobbling targets: a failed submission stays
/// on disk and is retried, so a dead network does not lose plays.
class ScrobbleOutbox {
  ScrobbleOutbox({
    required this.file,
    required List<ScrobbleTarget> targets,
    this.maxEntries = 1000,
    this.retryDelay = const Duration(seconds: 30),
  }) : targets = List.unmodifiable(targets);

  final File file;
  final List<ScrobbleTarget> targets;
  final int maxEntries;
  final Duration retryDelay;

  List<ScrobbleEntry> _queue = const [];
  bool _flushing = false;
  DateTime _lastAttempt = DateTime.fromMillisecondsSinceEpoch(0);

  int get pending => _queue.length;

  Future<void> load() async {
    try {
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return;
      _queue = decoded.map(ScrobbleEntry.fromJson).whereType<ScrobbleEntry>().toList();
    } on Object {
      _queue = const [];
    }
  }

  Future<void> enqueue(ScrobbleEntry entry) async {
    _queue = [..._queue, entry];
    if (_queue.length > maxEntries) _queue = _queue.sublist(_queue.length - maxEntries);
    await _persist();
  }

  Future<int> flush({bool force = false}) async {
    if (_flushing || _queue.isEmpty) return 0;
    if (!force && DateTime.now().difference(_lastAttempt) < retryDelay) return 0;
    _flushing = true;
    _lastAttempt = DateTime.now();
    try {
      final remaining = <ScrobbleEntry>[];
      var delivered = 0;
      for (final entry in _queue) {
        var ok = true;
        for (final target in targets.where((t) => t.enabled)) {
          try {
            ok = await target.submit(entry) && ok;
          } on Object {
            ok = false;
          }
        }
        if (ok) {
          delivered++;
        } else {
          remaining.add(entry);
        }
      }
      _queue = remaining;
      await _persist();
      return delivered;
    } finally {
      _flushing = false;
    }
  }

  Future<void> _persist() async {
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_queue.map((e) => e.toJson()).toList()));
    } on Object {
      // in-memory queue survives; only durability is lost
    }
  }
}
