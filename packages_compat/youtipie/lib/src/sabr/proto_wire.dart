import 'dart:convert';
import 'dart:typed_data';

class SabrProtocolException implements Exception {
  const SabrProtocolException(this.message);

  final String message;

  @override
  String toString() => 'SabrProtocolException: $message';
}

/// Minimal protobuf writer covering the wire types YouTube's SABR messages use.
class ProtoWriter {
  final BytesBuilder _buffer = BytesBuilder(copy: false);

  void int32(int field, int value) {
    _tag(field, 0);
    _varint(value);
  }

  void int64(int field, int value) => int32(field, value);

  void boolean(int field, bool value) => int32(field, value ? 1 : 0);

  void float(int field, double value) {
    _tag(field, 5);
    final data = ByteData(4)..setFloat32(0, value, Endian.little);
    _buffer.add(data.buffer.asUint8List());
  }

  void string(int field, String value) => bytes(field, utf8.encode(value));

  void bytes(int field, List<int> value) {
    _tag(field, 2);
    _varint(value.length);
    _buffer.add(value);
  }

  void message(int field, void Function(ProtoWriter writer) build) {
    final child = ProtoWriter();
    build(child);
    bytes(field, child.toBytes());
  }

  void packedInt32(int field, Iterable<int> values) {
    final child = ProtoWriter();
    for (final value in values) {
      child._varint(value);
    }
    bytes(field, child.toBytes());
  }

  Uint8List toBytes() => _buffer.toBytes();

  void _tag(int field, int wireType) {
    if (field <= 0 || field > 536870911) throw SabrProtocolException('Invalid protobuf field $field');
    _varint((field << 3) | wireType);
  }

  void _varint(int input) {
    var value = input;
    while (true) {
      if ((value & ~0x7f) == 0) {
        _buffer.addByte(value);
        return;
      }
      _buffer.addByte((value & 0x7f) | 0x80);
      value = value >>> 7;
    }
  }
}

class ProtoTag {
  const ProtoTag(this.raw);

  final int raw;

  int get field => raw >>> 3;

  int get wireType => raw & 7;
}

class ProtoReader {
  ProtoReader(this._data, [this._position = 0, int? limit]) : _limit = limit ?? _data.length;

  final Uint8List _data;
  int _position;
  final int _limit;

  int get position => _position;

  bool get hasRemaining => _position < _limit;

  ProtoTag tag() {
    final raw = varint();
    final field = raw >>> 3;
    if (field <= 0 || field > 536870911) throw SabrProtocolException('Invalid protobuf field $field');
    return ProtoTag(raw);
  }

  int varint() {
    var result = 0;
    var shift = 0;
    for (var i = 0; i < 10; i++) {
      if (_position >= _limit) throw const SabrProtocolException('Truncated varint');
      final byte = _data[_position++];
      result |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) return result;
      shift += 7;
    }
    throw const SabrProtocolException('Varint too long');
  }

  bool boolean() => varint() != 0;

  Uint8List bytes([int maxSize = 1 << 31]) {
    final length = _readLength(maxSize);
    final end = _position + length;
    final result = Uint8List.sublistView(_data, _position, end);
    _position = end;
    return result;
  }

  ProtoReader slice([int maxSize = 1 << 31]) {
    final length = _readLength(maxSize);
    final start = _position;
    _position = start + length;
    return ProtoReader(_data, start, start + length);
  }

  String string([int maxSize = 1 << 31]) {
    final length = _readLength(maxSize);
    final end = _position + length;
    final result = utf8.decode(Uint8List.sublistView(_data, _position, end), allowMalformed: true);
    _position = end;
    return result;
  }

  void skip(ProtoTag tag) {
    switch (tag.wireType) {
      case 0:
        varint();
      case 1:
        _advance(8);
      case 2:
        _advance(_readLength(1 << 31));
      case 5:
        _advance(4);
      default:
        throw SabrProtocolException('Unsupported wire type ${tag.wireType}');
    }
  }

  int _readLength(int maxSize) {
    final length = varint();
    if (length < 0 || length > maxSize) throw SabrProtocolException('Invalid length $length');
    if (_position + length > _limit) throw const SabrProtocolException('Truncated field');
    return length;
  }

  void _advance(int count) {
    if (_position + count > _limit) throw const SabrProtocolException('Truncated field');
    _position += count;
  }
}

/// UMP part identifiers used by the SABR response stream.
abstract final class UmpPartType {
  static const mediaHeader = 20;
  static const media = 21;
  static const mediaEnd = 22;
  static const nextRequestPolicy = 35;
  static const formatInitializationMetadata = 42;
  static const sabrRedirect = 43;
  static const sabrError = 44;
  static const reloadPlayerResponse = 46;
  static const sabrContextUpdate = 57;
  static const streamProtectionStatus = 58;
  static const sabrContextSendingPolicy = 59;
  static const endOfTrack = 62;
}

class UmpPart {
  const UmpPart(this.type, this.data);

  final int type;
  final Uint8List data;
}

/// Incremental parser for UMP framing: `varint type`, `varint size`, payload.
class UmpReader {
  Uint8List _pending = Uint8List(0);

  void reset() => _pending = Uint8List(0);

  List<UmpPart> feed(List<int> chunk) {
    _pending = Uint8List.fromList([..._pending, ...chunk]);
    final parts = <UmpPart>[];
    var position = 0;
    while (true) {
      final type = _readVarint(_pending, position);
      if (type == null) break;
      final size = _readVarint(_pending, type.next);
      if (size == null) break;
      final end = size.next + size.value;
      if (end > _pending.length) break;
      parts.add(UmpPart(type.value, Uint8List.sublistView(_pending, size.next, end)));
      position = end;
    }
    if (position > 0) _pending = Uint8List.fromList(_pending.sublist(position));
    return parts;
  }

  /// UMP prefixes the byte length in the leading bits, unlike protobuf.
  static ({int value, int next})? _readVarint(Uint8List data, int start) {
    if (start >= data.length) return null;
    final first = data[start];
    final byteLength = first < 0x80
        ? 1
        : first < 0xc0
            ? 2
            : first < 0xe0
                ? 3
                : first < 0xf0
                    ? 4
                    : 5;
    if (data.length - start < byteLength) return null;
    final next = start + byteLength;
    switch (byteLength) {
      case 1:
        return (value: first, next: next);
      case 2:
        return (value: (first & 0x3f) + 64 * data[start + 1], next: next);
      case 3:
        return (value: (first & 0x1f) + 32 * (data[start + 1] + 256 * data[start + 2]), next: next);
      case 4:
        return (
          value: (first & 0x0f) + 16 * (data[start + 1] + 256 * (data[start + 2] + 256 * data[start + 3])),
          next: next,
        );
      default:
        return (
          value: data[start + 1] + 256 * (data[start + 2] + 256 * (data[start + 3] + 256 * data[start + 4])),
          next: next,
        );
    }
  }
}
