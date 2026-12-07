import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'cast_protocol.dart';

/// A CASTV2 connection to one device: launches the default media receiver and
/// drives playback through the media namespace.
class CastClient {
  CastClient({required this.host, this.port = CastNamespaces.port});

  final String host;
  final int port;

  Socket? _socket;
  final _incoming = StreamController<CastMessage>.broadcast();
  final _pending = <int>[];
  int _requestId = 0;

  String? transportId;
  int? mediaSessionId;
  bool get isConnected => _socket != null;

  Stream<CastMessage> get messages => _incoming.stream;

  Future<void> connect() async {
    final socket = await SecureSocket.connect(
      host,
      port,
      onBadCertificate: (_) => true,
      timeout: const Duration(seconds: 6),
    );
    _socket = socket;
    socket.listen((chunk) {
      _pending.addAll(chunk);
      while (_pending.length >= 4) {
        final length = (_pending[0] << 24) | (_pending[1] << 16) | (_pending[2] << 8) | _pending[3];
        if (_pending.length < 4 + length) break;
        final body = Uint8List.fromList(_pending.sublist(4, 4 + length));
        _pending.removeRange(0, 4 + length);
        final message = CastMessage.decode(body);
        if (message != null) _incoming.add(message);
      }
    }, onError: (_) => close());

    send(CastMessage(
      sourceId: 'sender-0',
      destinationId: 'receiver-0',
      namespace: CastNamespaces.connection,
      payloadUtf8: '{"type":"CONNECT"}',
    ));
  }

  void send(CastMessage message) => _socket?.add(message.encode());

  Future<String?> launch({String appId = CastNamespaces.defaultMediaReceiver}) async {
    send(CastMessage(
      sourceId: 'sender-0',
      destinationId: 'receiver-0',
      namespace: CastNamespaces.receiver,
      payloadUtf8: jsonEncode({'type': 'LAUNCH', 'appId': appId, 'requestId': ++_requestId}),
    ));
    try {
      final response = await messages
          .firstWhere((m) => m.namespace == CastNamespaces.receiver && (m.payloadUtf8?.contains('transportId') ?? false))
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(response.payloadUtf8!);
      final status = decoded is Map ? decoded['status'] : null;
      final apps = status is Map ? status['applications'] : null;
      if (apps is List && apps.isNotEmpty && apps.first is Map) {
        transportId = (apps.first as Map)['transportId']?.toString();
      }
    } on Object {
      return null;
    }
    if (transportId != null) {
      send(CastMessage(
        sourceId: 'sender-0',
        destinationId: transportId!,
        namespace: CastNamespaces.connection,
        payloadUtf8: '{"type":"CONNECT"}',
      ));
    }
    return transportId;
  }

  Future<void> load(
    String url, {
    String contentType = 'audio/mpeg',
    String? title,
    String? subtitle,
    String? imageUrl,
    Duration? duration,
  }) async {
    final target = transportId ?? 'receiver-0';
    send(CastMessage(
      sourceId: 'sender-0',
      destinationId: target,
      namespace: CastNamespaces.media,
      payloadUtf8: jsonEncode({
        'type': 'LOAD',
        'requestId': ++_requestId,
        'autoplay': true,
        'media': {
          'contentId': url,
          'contentType': contentType,
          'streamType': 'BUFFERED',
          if (title != null) 'metadata': {
            'type': 0,
            'metadataType': 0,
            'title': title,
            if (subtitle != null) 'subtitle': subtitle,
            if (imageUrl != null) 'images': [{'url': imageUrl}],
          },
          if (duration != null) 'duration': duration.inMilliseconds / 1000,
        },
      }),
    ));
    try {
      final response = await messages
          .firstWhere((m) => m.namespace == CastNamespaces.media && (m.payloadUtf8?.contains('mediaSessionId') ?? false))
          .timeout(const Duration(seconds: 12));
      final decoded = jsonDecode(response.payloadUtf8!);
      if (decoded is Map && decoded['mediaSessionId'] is int) {
        mediaSessionId = decoded['mediaSessionId'] as int;
      }
    } on Object {
      // the receiver still plays; only our session id is missing
    }
  }

  void _mediaCommand(String type, {Map<String, dynamic> extra = const {}}) {
    final target = transportId ?? 'receiver-0';
    send(CastMessage(
      sourceId: 'sender-0',
      destinationId: target,
      namespace: CastNamespaces.media,
      payloadUtf8: jsonEncode({
        'type': type,
        'requestId': ++_requestId,
        if (mediaSessionId != null) 'mediaSessionId': mediaSessionId,
        ...extra,
      }),
    ));
  }

  void play() => _mediaCommand('PLAY');
  void pause() => _mediaCommand('PAUSE');
  void stop() => _mediaCommand('STOP');
  void seek(Duration position) => _mediaCommand('SEEK', extra: {'currentTime': position.inMilliseconds / 1000});

  void setVolume(double level) {
    send(CastMessage(
      sourceId: 'sender-0',
      destinationId: 'receiver-0',
      namespace: CastNamespaces.receiver,
      payloadUtf8: jsonEncode({
        'type': 'SET_VOLUME',
        'requestId': ++_requestId,
        'volume': {'level': level.clamp(0.0, 1.0)},
      }),
    ));
  }

  void close() {
    send(CastMessage(
      sourceId: 'sender-0',
      destinationId: transportId ?? 'receiver-0',
      namespace: CastNamespaces.connection,
      payloadUtf8: '{"type":"CLOSE"}',
    ));
    _socket?.destroy();
    _socket = null;
    if (!_incoming.isClosed) _incoming.close();
  }
}
