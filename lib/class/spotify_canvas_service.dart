import 'spotify_canvas.dart';

/// Caches Canvas lookups so a scrolling list does not re-request the same track.
class SpotifyCanvasService {
  SpotifyCanvasService({required SpotifyCanvas resolver, this.capacity = 256}) : _resolver = resolver;

  final SpotifyCanvas _resolver;
  final int capacity;
  final Map<String, String?> _cache = {};
  final _order = <String>[];

  bool get enabled => _resolver.enabled;

  Future<String?> canvasFor(String trackId) async {
    if (!enabled || trackId.isEmpty) return null;
    if (_cache.containsKey(trackId)) return _cache[trackId];
    final url = await _resolver.resolve(trackId);
    _remember(trackId, url);
    return url;
  }

  /// Resolves a batch with bounded concurrency; failures resolve to null.
  Future<Map<String, String?>> resolveAll(Iterable<String> trackIds, {int concurrency = 4}) async {
    final ids = trackIds.toSet().toList();
    final results = <String, String?>{};
    for (var start = 0; start < ids.length; start += concurrency) {
      final slice = ids.skip(start).take(concurrency);
      final resolved = await Future.wait(slice.map((id) async => MapEntry(id, await canvasFor(id))));
      for (final entry in resolved) {
        results[entry.key] = entry.value;
      }
    }
    return results;
  }

  void _remember(String id, String? url) {
    _cache[id] = url;
    _order.add(id);
    while (_order.length > capacity) {
      final evicted = _order.removeAt(0);
      _cache.remove(evicted);
    }
  }

  void clear() {
    _cache.clear();
    _order.clear();
  }
}
