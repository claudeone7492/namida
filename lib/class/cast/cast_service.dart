import 'cast_client.dart';
import 'cast_discovery.dart';

/// Entry point for the cast stack: discover, connect, hand back a client.
class CastService {
  CastService({CastDiscovery? discovery}) : discovery = discovery ?? CastDiscovery();

  final CastDiscovery discovery;
  CastClient? _client;
  CastDevice? device;

  CastClient? get client => _client;
  bool get isConnected => _client?.isConnected ?? false;

  Future<List<CastDevice>> devices() => discovery.discover();

  Future<bool> connect(CastDevice target) async {
    await disconnect();
    final client = CastClient(host: target.host, port: target.port);
    await client.connect();
    final transport = await client.launch();
    if (transport == null) {
      client.close();
      return false;
    }
    _client = client;
    device = target;
    return true;
  }

  Future<void> playUrl(
    String url, {
    String contentType = 'audio/mpeg',
    String? title,
    String? subtitle,
    String? imageUrl,
  }) async {
    await _client?.load(url, contentType: contentType, title: title, subtitle: subtitle, imageUrl: imageUrl);
  }

  Future<void> disconnect() async {
    _client?.close();
    _client = null;
    device = null;
  }
}
