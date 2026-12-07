import 'dart:convert';
import 'dart:typed_data';

/// CASTV2 framing: a 4-byte big-endian length prefix followed by a protobuf
/// `CastMessage`. Hand-rolled because the app has no protobuf dependency.
class CastMessage {
  const CastMessage({
    required this.sourceId,
    required this.destinationId,
    required this.namespace,
    this.payloadUtf8,
  });

  final String sourceId;
  final String destinationId;
  final String namespace;
  final String? payloadUtf8;

  Uint8List encode() {
    final out = BytesBuilder();
    _varint(out, (1 << 3) | 0); // protocol_version = CASTV2_1_0 (0)
    _varint(out, 0);
    _string(out, 2, sourceId);
    _string(out, 3, destinationId);
    _string(out, 4, namespace);
    _varint(out, (5 << 3) | 0); // payload_type = STRING
    _varint(out, 0);
    if (payloadUtf8 != null) _string(out, 6, payloadUtf8!);

    final body = out.takeBytes();
    final framed = Uint8List(4 + body.length);
    ByteData.view(framed.buffer).setUint32(0, body.length);
    framed.setRange(4, framed.length, body);
    return framed;
  }

  static CastMessage? decode(Uint8List body) {
    var i = 0;
    String? sourceId, destinationId, namespace, payload;
    while (i < body.length) {
      final tag = _readVarint(body, i);
      if (tag == null) return null;
      i = tag.next;
      final field = tag.value >> 3;
      final wire = tag.value & 7;
      if (wire == 0) {
        final v = _readVarint(body, i);
        if (v == null) return null;
        i = v.next;
      } else if (wire == 2) {
        final len = _readVarint(body, i);
        if (len == null) return null;
        i = len.next;
        if (i + len.value > body.length) return null;
        final chunk = body.sublist(i, i + len.value);
        i += len.value;
        switch (field) {
          case 2:
            sourceId = utf8.decode(chunk, allowMalformed: true);
          case 3:
            destinationId = utf8.decode(chunk, allowMalformed: true);
          case 4:
            namespace = utf8.decode(chunk, allowMalformed: true);
          case 6:
            payload = utf8.decode(chunk, allowMalformed: true);
        }
      } else if (wire == 5) {
        i += 4;
      } else if (wire == 1) {
        i += 8;
      } else {
        return null;
      }
    }
    if (sourceId == null || destinationId == null || namespace == null) return null;
    return CastMessage(sourceId: sourceId, destinationId: destinationId, namespace: namespace, payloadUtf8: payload);
  }

  static void _varint(BytesBuilder out, int value) {
    var v = value;
    while (v >= 0x80) {
      out.addByte((v & 0x7f) | 0x80);
      v >>= 7;
    }
    out.addByte(v);
  }

  static void _string(BytesBuilder out, int field, String value) {
    final bytes = utf8.encode(value);
    _varint(out, (field << 3) | 2);
    _varint(out, bytes.length);
    out.add(bytes);
  }

  static ({int value, int next})? _readVarint(Uint8List data, int start) {
    var result = 0;
    var shift = 0;
    var i = start;
    while (i < data.length) {
      final b = data[i++];
      result |= (b & 0x7f) << shift;
      if (b < 0x80) return (value: result, next: i);
      shift += 7;
      if (shift > 63) return null;
    }
    return null;
  }
}

abstract final class CastNamespaces {
  static const connection = 'urn:x-cast:com.google.cast.tp.connection';
  static const heartbeat = 'urn:x-cast:com.google.cast.tp.heartbeat';
  static const receiver = 'urn:x-cast:com.google.cast.receiver';
  static const media = 'urn:x-cast:com.google.cast.media';
  static const defaultMediaReceiver = 'CC1AD845';
  static const port = 8009;
}
