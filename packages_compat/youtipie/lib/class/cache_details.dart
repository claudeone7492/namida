import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../src/cache_dir.dart';

enum YoutiPieSection { streamInfoItem, videoStreams, missingInfo }

/// Shared on-disk layout: `<root>/<section>/<account|anon>/<key>.json`.
///
/// Each file is `{"savedAt": <ms>, "data": {...}}`, which lets readers age an
/// entry without decoding the payload twice.
abstract final class _CacheStore {
  static Directory? root() {
    final path = CacheDirectory.path;
    if (path == null) return null;
    return Directory('$path/youtipie_cache');
  }

  static Directory? sectionDir(YoutiPieSection section, String? accountId) {
    final base = root();
    if (base == null) return null;
    final account = (accountId == null || accountId.isEmpty) ? 'anon' : _safe(accountId);
    return Directory('${base.path}/${section.name}/$account');
  }

  static File? file(YoutiPieSection section, String? accountId, String? key) {
    final dir = sectionDir(section, accountId);
    if (dir == null || key == null || key.isEmpty) return null;
    return File('${dir.path}/${_safe(key)}.json');
  }

  static String _safe(String value) => value.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

  static Map<String, dynamic>? decode(File file) {
    try {
      if (!file.existsSync()) return null;
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) return null;
      final data = raw['data'];
      return data is Map ? data.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  static int? savedAt(File file) {
    try {
      if (!file.existsSync()) return null;
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) return null;
      final value = raw['savedAt'];
      return value is int ? value : null;
    } catch (_) {
      return null;
    }
  }

  static bool write(File file, Map<String, Object?> data) {
    try {
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(jsonEncode({'savedAt': DateTime.now().millisecondsSinceEpoch, 'data': data}));
      return true;
    } catch (_) {
      return false;
    }
  }

  static List<File> files(YoutiPieSection section, String? accountId) {
    final dir = sectionDir(section, accountId);
    if (dir == null || !dir.existsSync()) return const [];
    try {
      return dir.listSync().whereType<File>().where((file) => file.path.endsWith('.json')).toList();
    } catch (_) {
      return const [];
    }
  }

  static String keyOf(File file) {
    final name = file.uri.pathSegments.last;
    return name.endsWith('.json') ? name.substring(0, name.length - 5) : name;
  }

  /// Resolves `$.a.b.c` against [map]. Missing segments yield null.
  static Object? extract(Map<String, dynamic> map, String path) {
    var current = path.trim();
    if (current.startsWith(r'$')) current = current.substring(1);
    if (current.startsWith('.')) current = current.substring(1);
    Object? node = map;
    for (final segment in current.split('.')) {
      if (segment.isEmpty) continue;
      if (node is Map) {
        node = node[segment];
      } else {
        return null;
      }
    }
    return node;
  }
}

/// Keyless, section-wide access used by local search to walk every entry.
class CacheDetailsBase {
  const CacheDetailsBase(this.section, this.key, this.accountId);

  final YoutiPieSection section;
  final String? key;
  final String? Function() accountId;

  void loadEverythingExtractedSync(List<String> paths, void Function(String key, List<Object?> values) onRow) {
    for (final file in _CacheStore.files(section, accountId())) {
      final map = _CacheStore.decode(file);
      if (map == null) continue;
      onRow(_CacheStore.keyOf(file), [for (final path in paths) _CacheStore.extract(map, path)]);
    }
  }

  void loadEverythingSync(void Function(Map<String, dynamic>) onRow) {
    for (final file in _CacheStore.files(section, accountId())) {
      final map = _CacheStore.decode(file);
      if (map != null) onRow(map);
    }
  }

  List<Map<String, dynamic>> readAllMapsSync(List<String> keys) {
    final account = accountId();
    return [
      for (final key in keys)
        if (_CacheStore.file(section, account, key) case final file?)
          if (_CacheStore.decode(file) case final map?) map,
    ];
  }

  void close() {}
}

/// One typed cache entry.
///
/// [fromMap] and [toMap] are required for the entry to persist; entries without
/// them behave as a permanent miss, which is what the ported models without a
/// deserializer need.
class CacheDetails<T> {
  const CacheDetails({
    required this.section,
    required this.key,
    required this.accountId,
    this.fromMap,
    this.toMap,
    this.maxPeriod = const Duration(days: 30),
  });

  final YoutiPieSection section;
  final String key;
  final String? Function() accountId;
  final T Function(Map<String, dynamic> map)? fromMap;
  final Map<String, Object?> Function(T value)? toMap;
  final Duration maxPeriod;

  bool get canPersist => fromMap != null && toMap != null;

  CacheDetails<T> withMaxPeriod({required Duration allowedDuration}) => CacheDetails(
    section: section,
    key: key,
    accountId: accountId,
    fromMap: fromMap,
    toMap: toMap,
    maxPeriod: allowedDuration,
  );

  File? get _file => _CacheStore.file(section, accountId(), key);

  /// Returns the stored value with a freshness flag, or null when nothing usable
  /// is on disk.
  (T, bool)? readSyncRaw() {
    final decode = fromMap;
    final file = _file;
    if (decode == null || file == null) return null;
    final map = _CacheStore.decode(file);
    if (map == null) return null;
    final T value;
    try {
      value = decode(map);
    } catch (_) {
      return null;
    }
    final savedAt = _CacheStore.savedAt(file);
    final age = savedAt == null ? null : Duration(milliseconds: DateTime.now().millisecondsSinceEpoch - savedAt);
    return (value, age != null && age <= maxPeriod);
  }

  Future<T?> read() async {
    final hit = readSyncRaw();
    if (hit == null) return null;
    final (value, fresh) = hit;
    return fresh ? value : null;
  }

  T? readSync() {
    final hit = readSyncRaw();
    if (hit == null) return null;
    final (value, fresh) = hit;
    return fresh ? value : null;
  }

  /// Reads regardless of [maxPeriod]; callers that validate the payload (for
  /// example with `hasExpired()`) use this instead of [read].
  T? readStale() => readSyncRaw()?.$1;

  Future<bool> write(T value) async {
    final encode = toMap;
    final file = _file;
    if (encode == null || file == null) return false;
    try {
      return _CacheStore.write(file, encode(value));
    } catch (_) {
      return false;
    }
  }

  Future<void> delete() async {
    try {
      final file = _file;
      if (file != null && await file.exists()) await file.delete();
    } catch (_) {}
  }
}
