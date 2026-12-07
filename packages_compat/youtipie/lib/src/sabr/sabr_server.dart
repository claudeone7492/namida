import 'dart:async';
import 'dart:io';

import 'sabr_codec.dart';
import 'sabr_stream.dart';

/// Serves a SABR session over loopback HTTP so the media player can consume it
/// as an ordinary URL.
class SabrAudioServer {
  SabrAudioServer._(this._server, this.url);

  static final _servers = <String, SabrAudioServer>{};

  final HttpServer _server;
  final String url;

  /// Returns a loopback URL for [bootstrap], reusing a server already started
  /// for the same video and format.
  static Future<String?> urlFor(SabrBootstrap bootstrap) async {
    final key = '${bootstrap.videoId}:${bootstrap.audioFormat.itag}';
    final existing = _servers[key];
    if (existing != null) return existing.url;
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final entry = SabrAudioServer._(
        server,
        'http://${InternetAddress.loopbackIPv4.address}:${server.port}/audio',
      );
      _servers[key] = entry;
      server.listen((request) => entry._handle(request, bootstrap));
      return entry.url;
    } catch (_) {
      return null;
    }
  }

  static Future<void> disposeAll() async {
    for (final entry in _servers.values) {
      await entry._server.close(force: true);
    }
    _servers.clear();
  }

  Future<void> _handle(HttpRequest request, SabrBootstrap bootstrap) async {
    final response = request.response;
    if (request.uri.path != '/audio') {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.parse(bootstrap.mimeType);
    response.headers.set(HttpHeaders.acceptRangesHeader, 'none');
    response.bufferOutput = false;
    try {
      await for (final chunk in SabrAudioStream(bootstrap: bootstrap).chunks()) {
        response.add(chunk.data);
        await response.flush();
      }
    } catch (_) {
      // The player has what it has; a truncated response is still better than
      // an exception escaping into the server loop.
    } finally {
      await response.close();
    }
  }
}
