import 'acoustic_fingerprint.dart';

class RecognitionMatch {
  const RecognitionMatch({required this.id, required this.score});
  final String id;
  final double score;

  @override
  String toString() => '$id ${(score * 100).toStringAsFixed(1)}%';
}

/// In-memory index of fingerprints for the local library.
class AcousticIndex {
  final Map<String, AcousticFingerprint> _prints = {};

  int get size => _prints.length;
  Iterable<String> get ids => _prints.keys;

  void add(String id, AcousticFingerprint fingerprint) {
    if (fingerprint.frames.isEmpty) return;
    _prints[id] = fingerprint;
  }

  void remove(String id) => _prints.remove(id);
  void clear() => _prints.clear();

  /// Best candidates for [sample], strongest first.
  List<RecognitionMatch> query(
    AcousticFingerprint sample, {
    int top = 5,
    double threshold = 0.72,
  }) {
    if (sample.frames.isEmpty) return const [];
    final matches = <RecognitionMatch>[];
    for (final entry in _prints.entries) {
      final score = sample.similarity(entry.value);
      if (score >= threshold) matches.add(RecognitionMatch(id: entry.key, score: score));
    }
    matches.sort((a, b) => b.score.compareTo(a.score));
    return matches.length > top ? matches.sublist(0, top) : matches;
  }

  RecognitionMatch? best(AcousticFingerprint sample, {double threshold = 0.72}) {
    final matches = query(sample, top: 1, threshold: threshold);
    return matches.isEmpty ? null : matches.first;
  }
}
