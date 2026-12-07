import 'dart:io';
import 'dart:typed_data';

import 'package:namida/class/acoustic_fingerprint.dart';
import 'package:namida/class/acoustic_recognition.dart';
import 'package:namida/class/features/boss_features.dart';
import 'package:namida/controller/indexer_controller.dart';
import 'package:namida/controller/platform/ffmpeg_executer/ffmpeg_executer.dart';

/// Decodes local audio to the 8 kHz mono PCM that [AcousticFingerprint] expects
/// and keeps the shared index populated from the library.
class BossRecognitionService {
  BossRecognitionService._();

  static final inst = BossRecognitionService._();

  static const _window = Duration(seconds: 20);
  static const _indexWindow = Duration(seconds: 12);
  static const _maxIndexedTracks = 400;

  final _executer = FFMPEGExecuter.platform();
  Future<void>? _initFuture;
  Future<void>? _indexFuture;
  bool _indexed = false;
  int _indexedCount = 0;

  int get indexedCount => _indexedCount;
  bool get isIndexed => _indexed;

  Future<void> _ensureInit() async {
    _initFuture ??= Future<void>.sync(() async => _executer.init());
    await _initFuture;
  }

  /// Decodes [path] to raw s16le mono at 8 kHz. Returns null when ffmpeg cannot
  /// read the file or the output is too short to fingerprint.
  Future<Int16List?> decodePcm16(String path, {Duration window = _window}) async {
    if (path.isEmpty) return null;
    await _ensureInit();
    final output = File('${Directory.systemTemp.path}/boss_pcm_${DateTime.now().microsecondsSinceEpoch}.raw');
    try {
      final ok = await _executer.ffmpegExecute([
        '-v', 'quiet', //
        '-i', path,
        '-t', '${window.inSeconds}',
        '-ac', '1',
        '-ar', '${AcousticFingerprint.sampleRate}',
        '-f', 's16le',
        '-y', output.path,
      ], noTimeout: true);
      if (!ok) return null;
      final bytes = await output.readAsBytes();
      if (bytes.length < AcousticFingerprint.frameSize * 4) return null;
      return Int16List.view(bytes.buffer, bytes.offsetInBytes, bytes.length ~/ 2);
    } catch (_) {
      return null;
    } finally {
      try {
        if (await output.exists()) await output.delete();
      } catch (_) {}
    }
  }

  /// Fingerprints the library once per session, capped so a large collection
  /// does not stall the caller.
  Future<void> ensureLibraryIndexed({void Function(int done, int total)? onProgress}) {
    if (_indexed) return Future.value();
    return _indexFuture ??= _indexLibrary(onProgress).whenComplete(() => _indexFuture = null);
  }

  Future<void> _indexLibrary(void Function(int done, int total)? onProgress) async {
    final paths = Indexer.inst.allTracksMappedByPath.keys.take(_maxIndexedTracks).toList();
    for (var i = 0; i < paths.length; i++) {
      final path = paths[i];
      if (!BossFeatures.recognition.ids.contains(path)) {
        final pcm = await decodePcm16(path, window: _indexWindow);
        if (pcm != null) BossFeatures.recognition.add(path, AcousticFingerprint.fromPcm16(pcm));
      }
      onProgress?.call(i + 1, paths.length);
    }
    _indexedCount = paths.length;
    _indexed = true;
  }

  /// Fingerprints [path] and scores it against the library.
  Future<List<RecognitionMatch>> identify(String path, {void Function(int done, int total)? onProgress}) async {
    final pcm = await decodePcm16(path);
    if (pcm == null) return const [];
    final sample = AcousticFingerprint.fromPcm16(pcm);
    if (sample.frames.isEmpty) return const [];
    await ensureLibraryIndexed(onProgress: onProgress);
    return BossFeatures.recognition.query(sample);
  }
}
