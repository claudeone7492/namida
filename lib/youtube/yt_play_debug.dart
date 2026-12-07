import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Ring buffer of the decisions that lead up to a YouTube stream playing.
///
/// Stream resolution has many fallbacks (client rotation, cache, HLS manifest),
/// and by the time the player reports an error the reason is gone. Everything
/// relevant is recorded here as it happens and flushed to a file the moment
/// playback fails, so the log can be pulled off the device without a debugger.
abstract final class YtPlayDebug {
  static const _fileName = 'boss_yt_play.log';
  static const _maxLines = 600;

  static final List<String> _lines = [];
  static String? lastSavedPath;
  static bool enabled = true;

  static void log(String tag, Object? message) {
    if (!enabled) return;
    final stamp = DateTime.now().toIso8601String();
    _lines.add('$stamp [$tag] ${message ?? ''}');
    if (_lines.length > _maxLines) _lines.removeRange(0, _lines.length - _maxLines);
  }

  /// Keeps the host, the expiry and the itag; drops the signature material so
  /// the file stays small and does not carry a working URL.
  static String describeUrl(String? url) {
    if (url == null || url.isEmpty) return '<none>';
    final uri = Uri.tryParse(url);
    if (uri == null) return '<unparsable>';
    final segments = uri.pathSegments;
    final expireIndex = segments.indexOf('expire');
    final expire = expireIndex >= 0 && expireIndex + 1 < segments.length
        ? segments[expireIndex + 1]
        : uri.queryParameters['expire'];
    final expireSeconds = int.tryParse(expire ?? '');
    final ttl = expireSeconds == null
        ? 'ttl=?'
        : 'ttl=${((expireSeconds - DateTime.now().millisecondsSinceEpoch ~/ 1000) / 60).round()}m';
    final itag = uri.queryParameters['itag'];
    return '${uri.host}${uri.path.startsWith('/api/manifest') ? '/api/manifest' : uri.path.length > 24 ? uri.path.substring(0, 24) : uri.path} '
        '$ttl${itag == null ? '' : ' itag=$itag'}';
  }

  static String _header(String reason) =>
      'boss ${DateTime.now().toIso8601String()} reason=$reason lines=${_lines.length}';

  /// Writes the buffer to the first writable location and returns that path.
  /// `Download` is preferred because it is reachable from any file manager;
  /// the app's external files dir is the fallback.
  static Future<String?> save({String reason = ''}) async {
    final body = '${_header(reason)}\n${_lines.join('\n')}\n';
    final candidates = <String>[];

    if (Platform.isAndroid) candidates.add('/storage/emulated/0/Download/$_fileName');
    final external = await getExternalStorageDirectory();
    if (external != null) candidates.add('${external.path}/$_fileName');
    try {
      candidates.add('${(await getApplicationDocumentsDirectory()).path}/$_fileName');
    } catch (_) {}

    for (final path in candidates) {
      try {
        final file = File(path);
        await file.parent.create(recursive: true);
        await file.writeAsString(body, flush: true);
        lastSavedPath = path;
        return path;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  static String get preview => _lines.join('\n');
}
