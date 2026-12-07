import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class CastDevice {
  const CastDevice({required this.name, required this.host, required this.port, this.id = '', this.model = ''});
  final String name;
  final String host;
  final int port;
  final String id;
  final String model;

  @override
  String toString() => '$name ($host:$port)';
}

/// Discovers Chromecast devices over mDNS (`_googlecast._tcp.local`).
class CastDiscovery {
  CastDiscovery({this.timeout = const Duration(seconds: 4)});
  final Duration timeout;

  Future<List<CastDevice>> discover() async {
    final results = <String, CastDevice>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.multicastHops = 4;
      final query = _buildQuery('_googlecast._tcp.local');

      final done = Completer<void>();
      socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket?.receive();
        if (datagram == null) return;
        final parsed = _parseResponse(datagram.data);
        for (final entry in parsed) {
          results[entry.host] ??= entry;
        }
      }, onError: (_) {}, onDone: () => done.isCompleted ? null : done.complete());

      final target = InternetAddress('224.0.0.251');
      socket.send(query, target, 5353);
      await Future.any([done.future, Future<void>.delayed(timeout)]);
    } on Object {
      return const [];
    } finally {
      socket?.close();
    }
    return results.values.toList();
  }

  Uint8List _buildQuery(String name) {
    final out = BytesBuilder();
    out.add([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0]); // id=0, QDCOUNT=1
    for (final label in name.split('.')) {
      if (label.isEmpty) continue;
      out.addByte(label.length);
      out.add(label.codeUnits);
    }
    out.addByte(0);
    out.add([0, 12, 0, 1]); // PTR, IN
    return out.takeBytes();
  }

  List<CastDevice> _parseResponse(Uint8List data) {
    if (data.length < 12) return const [];
    final qd = (data[4] << 8) | data[5];
    final an = (data[6] << 8) | data[7];
    var offset = 12;
    for (var i = 0; i < qd; i++) {
      final name = _readName(data, offset);
      if (name == null) return const [];
      offset = name.next + 4;
    }

    final names = <String, String>{}; // fullName -> instance
    final targets = <String, ({String target, int port})>{};
    final txt = <String, Map<String, String>>{};
    final addrs = <String, String>{};

    for (var i = 0; i < an && offset < data.length; i++) {
      final name = _readName(data, offset);
      if (name == null) break;
      offset = name.next;
      if (offset + 10 > data.length) break;
      final type = (data[offset] << 8) | data[offset + 1];
      final rdlen = (data[offset + 8] << 8) | data[offset + 9];
      offset += 10;
      if (offset + rdlen > data.length) break;
      final rdata = data.sublist(offset, offset + rdlen);

      if (type == 12) {
        final target = _readName(data, offset);
        if (target != null) names[target.value] = name.value;
      } else if (type == 33 && rdlen >= 6) {
        final port = (rdata[4] << 8) | rdata[5];
        final target = _readName(data, offset);
        if (target != null) targets[name.value] = (target: target.value, port: port);
      } else if (type == 16) {
        final map = <String, String>{};
        var p = 0;
        while (p < rdata.length) {
          final len = rdata[p++];
          if (p + len > rdata.length) break;
          final pair = utf8.decode(rdata.sublist(p, p + len), allowMalformed: true);
          p += len;
          final eq = pair.indexOf('=');
          if (eq > 0) map[pair.substring(0, eq)] = pair.substring(eq + 1);
        }
        txt[name.value] = map;
      } else if (type == 1 && rdlen == 4) {
        addrs[name.value] = '${rdata[0]}.${rdata[1]}.${rdata[2]}.${rdata[3]}';
      }
      offset += rdlen;
    }

    final devices = <CastDevice>[];
    for (final entry in names.entries) {
      final service = targets[entry.key];
      if (service == null) continue;
      final host = addrs[service.target] ?? service.target;
      final info = txt[entry.key] ?? const {};
      devices.add(CastDevice(
        name: info['fn'] ?? entry.value,
        host: host,
        port: service.port,
        id: info['id'] ?? '',
        model: info['md'] ?? '',
      ));
    }
    return devices;
  }

  ({String value, int next})? _readName(Uint8List data, int start) {
    final labels = <String>[];
    var i = start;
    var jumped = false;
    var next = start;
    var guard = 0;
    while (i < data.length && guard++ < 64) {
      final len = data[i];
      if (len == 0) {
        i++;
        if (!jumped) next = i;
        break;
      }
      if ((len & 0xc0) == 0xc0) {
        if (i + 1 >= data.length) return null;
        final pointer = ((len & 0x3f) << 8) | data[i + 1];
        if (!jumped) next = i + 2;
        jumped = true;
        i = pointer;
        continue;
      }
      if (i + 1 + len > data.length) return null;
      labels.add(utf8.decode(data.sublist(i + 1, i + 1 + len), allowMalformed: true));
      i += 1 + len;
    }
    return (value: labels.join('.'), next: next);
  }
}
