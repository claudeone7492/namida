import 'dart:async';
import 'dart:convert';

import 'addon_source.dart';
import 'jiosaavn_source.dart';
import 'source_provider.dart';

/// Owns the enabled sources and fans a search out to all of them.
class SourceRegistry {
  SourceRegistry({List<MusicSource>? sources, this.perSourceTimeout = const Duration(seconds: 6)})
      : sources = sources ?? [JioSaavnSource()];

  final List<MusicSource> sources;
  final Duration perSourceTimeout;

  List<AddonManifest> get addons => sources.whereType<AddonSource>().map((s) => s.manifest).toList();

  void addAddon(AddonManifest manifest) {
    if (sources.any((s) => s.id == 'addon:${manifest.id}')) return;
    sources.add(AddonSource(manifest));
  }

  void removeSource(String id) => sources.removeWhere((s) => s.id == id);

  Future<List<SourceTrack>> searchAll(String query, {int limit = 20}) async {
    final futures = sources.where((s) => s.enabled).map((source) async {
      try {
        return await source.search(query, limit: limit).timeout(perSourceTimeout);
      } on Object {
        return const <SourceTrack>[];
      }
    });
    final results = await Future.wait(futures);
    return results.expand((e) => e).toList();
  }

  String encodeConfig() => jsonEncode({'addons': addons.map((a) => a.toJson()).toList()});

  void loadConfig(String? raw) {
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final addons = decoded['addons'];
      if (addons is! List) return;
      for (final entry in addons) {
        final manifest = AddonManifest.tryParse(entry);
        if (manifest != null) addAddon(manifest);
      }
    } on FormatException {
      // a corrupt config must not stop startup
    }
  }
}
