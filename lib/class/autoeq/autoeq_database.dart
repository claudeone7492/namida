import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:basic_audio_handler/basic_audio_handler.dart';

/// One AutoEQ parametric preset, kept as the raw filter string until it is applied.
class AutoEqEntry {
  final String source;
  final String form;
  final String model;
  final double preamp;
  final String filters;

  late final String searchText = '$source $form $model'.toLowerCase();

  AutoEqEntry({
    required this.source,
    required this.form,
    required this.model,
    required this.preamp,
    required this.filters,
  });

  String get subtitle => [source, form].where((part) => part.isNotEmpty).join(' · ');

  int get bandCount => filters.split(';').length;

  List<EqualizerBand> toBands({int startId = 0}) {
    final bands = <EqualizerBand>[];
    var id = startId;
    for (final raw in filters.split(';')) {
      final parts = raw.split(',');
      if (parts.length < 4) continue;
      final type = _typeOf(parts[0]);
      final frequency = double.tryParse(parts[1]);
      if (type == null || frequency == null) continue;
      bands.add(
        EqualizerBand(
          id: id++,
          frequency: frequency,
          gain: double.tryParse(parts[2]) ?? 0,
          q: double.tryParse(parts[3]) ?? EqualizerBand.kDefaultQ,
          type: type,
        ),
      );
    }
    return bands;
  }

  static EqualizerBandType? _typeOf(String raw) => switch (raw) {
    'PK' => EqualizerBandType.peak,
    'LS' || 'LSC' => EqualizerBandType.lowShelf,
    'HS' || 'HSC' => EqualizerBandType.highShelf,
    'LP' || 'LPQ' => EqualizerBandType.lowPass,
    'HP' || 'HPQ' => EqualizerBandType.highPass,
    'BP' => EqualizerBandType.bandPass,
    'NO' => EqualizerBandType.notch,
    'AP' => EqualizerBandType.allPass,
    _ => null,
  };
}

/// The complete AutoEQ result set bundled with the app.
///
/// Generated from github.com/jaakkopasanen/AutoEq at [sourceCommit] by walking
/// `results/**/*ParametricEQ.txt` (8,850 presets across 23 measurement sources).
class AutoEqDatabase {
  AutoEqDatabase._();

  static final inst = AutoEqDatabase._();

  static const assetPath = 'assets/autoeq/autoeq.tsv';
  static const sourceCommit = '7ae0f56';

  List<AutoEqEntry>? _entries;

  List<AutoEqEntry>? get cached => _entries;

  Future<List<AutoEqEntry>> load() async {
    final cached = _entries;
    if (cached != null) return cached;

    final raw = await rootBundle.loadString(assetPath);
    final entries = <AutoEqEntry>[];
    for (final line in const LineSplitter().convert(raw)) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final parts = line.split('\t');
      if (parts.length < 5) continue;
      if (!parts[4].contains(',')) continue;
      entries.add(
        AutoEqEntry(
          source: parts[0],
          form: parts[1],
          model: parts[2],
          preamp: double.tryParse(parts[3]) ?? 0,
          filters: parts[4],
        ),
      );
    }
    _entries = entries;
    return entries;
  }
}
