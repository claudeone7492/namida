import 'dart:io';

import 'package:flutter/foundation.dart';

import '../acoustic_recognition.dart';
import '../cast/cast_service.dart';
import '../spotify_canvas.dart';
import '../spotify_canvas_service.dart';

/// Process-wide holders for the ported features, so UI code has one place to
/// reach them and tests can swap implementations.
abstract final class BossFeatures {
  static CastService cast = CastService();
  static AcousticIndex recognition = AcousticIndex();
  static SpotifyCanvasService? _canvas;
  static String? _canvasToken;

  /// Reads the token from settings without making this layer depend on them.
  static String Function()? canvasTokenLoader;

  /// Canvas is optional: without a token the service stays disabled and every
  /// lookup returns null, so callers never need a null check.
  static SpotifyCanvasService get canvas {
    final token = canvasTokenLoader?.call() ?? '';
    if (_canvas == null || token != _canvasToken) {
      _canvasToken = token;
      _canvas = SpotifyCanvasService(resolver: SpotifyCanvas(accessToken: token));
    }
    return _canvas!;
  }

  static void configureCanvas({required String accessToken}) {
    _canvasToken = accessToken;
    _canvas = SpotifyCanvasService(resolver: SpotifyCanvas(accessToken: accessToken));
  }

  /// Drops everything that holds a socket or a cache, for sign-out and tests.
  static Future<void> reset() async {
    await cast.disconnect();
    cast = CastService();
    recognition.clear();
    _canvas = null;
  }

  @visibleForTesting
  static File outboxFile(String name) => File('${Directory.systemTemp.path}/boss_$name.json');
}
