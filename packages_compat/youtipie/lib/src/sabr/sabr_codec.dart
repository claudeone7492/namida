import 'dart:convert';
import 'dart:typed_data';

import 'proto_wire.dart';

class SabrFormatId {
  const SabrFormatId(this.itag, {this.lastModified = 0, this.xtags});

  final int itag;
  final int lastModified;
  final String? xtags;

  bool matches(SabrFormatId other) =>
      itag == other.itag &&
      (other.lastModified == 0 || lastModified == other.lastModified) &&
      (other.xtags == null || other.xtags!.isEmpty || xtags == other.xtags);

  @override
  String toString() => 'SabrFormatId($itag, $lastModified)';
}

enum SabrMediaType { audio, video }

class SabrMediaHeader {
  const SabrMediaHeader({
    required this.headerId,
    required this.formatId,
    this.videoId,
    this.startRange = 0,
    this.compressionAlgorithm = 0,
    this.isInitSegment = false,
    this.sequenceNumber = 0,
    this.startMs = 0,
    this.durationMs = 0,
    this.contentLength = 0,
  });

  final int headerId;
  final SabrFormatId formatId;
  final String? videoId;
  final int startRange;
  final int compressionAlgorithm;
  final bool isInitSegment;
  final int sequenceNumber;
  final int startMs;
  final int durationMs;
  final int contentLength;

  int get endMs => startMs + durationMs;
}

class SabrFormatInitialization {
  const SabrFormatInitialization({required this.formatId, this.endTimeMs, this.endSegmentNumber, this.durationMs});

  final SabrFormatId formatId;
  final int? endTimeMs;
  final int? endSegmentNumber;
  final int? durationMs;
}

class SabrNextRequestPolicy {
  const SabrNextRequestPolicy({
    this.targetAudioReadaheadMs = 0,
    this.minAudioReadaheadMs = 0,
    this.maxTimeSinceLastRequestMs = 0,
    this.backoffTimeMs = 0,
    this.playbackCookie,
  });

  final int targetAudioReadaheadMs;
  final int minAudioReadaheadMs;
  final int maxTimeSinceLastRequestMs;
  final int backoffTimeMs;
  final Uint8List? playbackCookie;
}

class SabrBufferedRange {
  const SabrBufferedRange({
    required this.formatId,
    this.startTimeMs = 0,
    required this.durationMs,
    this.startSegmentIndex = 0,
    this.endSegmentIndex = 0,
  });

  final SabrFormatId formatId;
  final int startTimeMs;
  final int durationMs;
  final int startSegmentIndex;
  final int endSegmentIndex;
}

class SabrBootstrap {
  const SabrBootstrap({
    required this.videoId,
    required this.serverAbrStreamingUrl,
    required this.videoPlaybackUstreamerConfig,
    required this.clientName,
    required this.clientVersion,
    required this.audioFormat,
    required this.discardVideoFormat,
    required this.discardVideoHeight,
    required this.durationMs,
    required this.mimeType,
    this.contentLengthBytes,
    this.audioTrackId,
    this.isDrc = false,
    this.poToken,
    this.requestUserAgent,
    this.requestOrigin,
  });

  final String videoId;
  final String serverAbrStreamingUrl;
  final Uint8List videoPlaybackUstreamerConfig;
  final int clientName;
  final String clientVersion;
  final SabrFormatId audioFormat;
  final SabrFormatId discardVideoFormat;
  final int discardVideoHeight;
  final int durationMs;
  final String mimeType;
  final int? contentLengthBytes;
  final String? audioTrackId;
  final bool isDrc;
  final Uint8List? poToken;
  final String? requestUserAgent;
  final String? requestOrigin;

  /// Builds a session from a `youtubei/v1/player` response, or returns null
  /// when the response does not carry everything SABR needs.
  static SabrBootstrap? fromPlayerResponse(
    Map json, {
    required int clientName,
    required String clientVersion,
    int? audioItag,
    String? userAgent,
    String? origin,
  }) {
    final streaming = json['streamingData'];
    if (streaming is! Map) return null;
    final url = streaming['serverAbrStreamingUrl'];
    if (url is! String || url.isEmpty) return null;

    final playerConfig = json['playerConfig'];
    final mediaCommon = playerConfig is Map ? playerConfig['mediaCommonConfig'] : null;
    final ustreamerConfig = mediaCommon is Map ? mediaCommon['mediaUstreamerRequestConfig'] : null;
    final encodedConfig = ustreamerConfig is Map ? ustreamerConfig['videoPlaybackUstreamerConfig'] : null;
    if (encodedConfig is! String || encodedConfig.isEmpty) return null;
    final config = _base64Url(encodedConfig, 64 * 1024);
    if (config == null) return null;

    final details = json['videoDetails'];
    final videoId = details is Map ? details['videoId'] : null;
    if (videoId is! String || videoId.isEmpty) return null;

    final adaptive = streaming['adaptiveFormats'];
    if (adaptive is! List) return null;

    Map? audio;
    Map? smallestVideo;
    for (final format in adaptive) {
      if (format is! Map) continue;
      final mime = '${format['mimeType'] ?? ''}';
      final lastModified = int.tryParse('${format['lastModified']}') ?? 0;
      if (mime.startsWith('audio/')) {
        if (audioItag != null && int.tryParse('${format['itag']}') != audioItag) continue;
        if (lastModified <= 0) continue;
        if (audio == null || (int.tryParse('${format['bitrate']}') ?? 0) > (int.tryParse('${audio!['bitrate']}') ?? 0)) {
          audio = format;
        }
      } else {
        final height = int.tryParse('${format['height']}') ?? 0;
        if (height <= 0 || lastModified <= 0) continue;
        if (smallestVideo == null ||
            height < (int.tryParse('${smallestVideo!['height']}') ?? 0) ||
            (height == (int.tryParse('${smallestVideo['height']}') ?? 0) &&
                (int.tryParse('${format['bitrate']}') ?? 0) < (int.tryParse('${smallestVideo['bitrate']}') ?? 0))) {
          smallestVideo = format;
        }
      }
    }
    if (audio == null || smallestVideo == null) return null;

    final lengthSeconds = int.tryParse('${details is Map ? details['lengthSeconds'] : ''}');
    final durationMs = int.tryParse('${audio['approxDurationMs']}') ?? (lengthSeconds == null ? null : lengthSeconds * 1000);
    if (durationMs == null || durationMs <= 0) return null;

    final audioTrack = audio['audioTrack'];
    return SabrBootstrap(
      videoId: videoId,
      serverAbrStreamingUrl: url,
      videoPlaybackUstreamerConfig: config,
      clientName: clientName,
      clientVersion: clientVersion,
      audioFormat: _formatId(audio),
      discardVideoFormat: _formatId(smallestVideo),
      discardVideoHeight: int.tryParse('${smallestVideo['height']}') ?? 144,
      durationMs: durationMs,
      mimeType: '${audio['mimeType']}'.split(';').first.trim(),
      contentLengthBytes: int.tryParse('${audio['contentLength']}'),
      audioTrackId: audioTrack is Map ? audioTrack['id'] as String? : null,
      isDrc: audio['isDrc'] == true,
      requestUserAgent: userAgent,
      requestOrigin: origin,
    );
  }

  static SabrFormatId _formatId(Map format) => SabrFormatId(
        int.tryParse('${format['itag']}') ?? 0,
        lastModified: int.tryParse('${format['lastModified']}') ?? 0,
        xtags: format['xtags'] as String?,
      );

  static Uint8List? _base64Url(String value, int maxBytes) {
    if (value.length > ((maxBytes + 2) ~/ 3) * 4) return null;
    try {
      final standard = value.replaceAll('-', '+').replaceAll('_', '/');
      final padded = standard.padRight(standard.length + (4 - standard.length % 4) % 4, '=');
      final decoded = base64Decode(padded);
      return decoded.length > maxBytes ? null : decoded;
    } catch (_) {
      return null;
    }
  }
}

abstract final class SabrCodec {
  static const _discardSentinel = 0x7fffffff;

  static Uint8List encodeRequest({
    required SabrBootstrap bootstrap,
    required int playerTimeMs,
    required bool initialized,
    required List<SabrBufferedRange> bufferedRanges,
    Uint8List? playbackCookie,
    SabrMediaType mediaType = SabrMediaType.audio,
    Uint8List? poToken,
  }) {
    if (mediaType == SabrMediaType.video) {
      throw const SabrProtocolException('SABR video streams are not supported');
    }
    final videoFormat = bootstrap.discardVideoFormat;
    final videoHeight = bootstrap.discardVideoHeight;
    final writer = ProtoWriter();

    writer.message(1, (state) {
      if (videoHeight != 0) state.int32(21, videoHeight);
      if (playerTimeMs != 0) state.int64(28, playerTimeMs);
      state.int32(34, 1);
      state.float(35, 1);
      state.int32(40, 1);
      if (bootstrap.isDrc) state.boolean(46, true);
      final track = bootstrap.audioTrackId;
      if (track != null && track.isNotEmpty) state.string(69, track);
    });

    if (initialized) {
      writer.message(2, (selected) => _writeFormatId(selected, bootstrap.audioFormat));
    }
    writer.message(2, (selected) => _writeFormatId(selected, videoFormat));
    for (final range in bufferedRanges) {
      writer.message(3, (buffered) => _writeBufferedRange(buffered, range));
    }
    writer.message(3, (discard) => _writeDiscardRange(discard, videoFormat));
    writer.bytes(5, bootstrap.videoPlaybackUstreamerConfig);
    writer.message(16, (audio) => _writeFormatId(audio, bootstrap.audioFormat));
    writer.message(17, (video) => _writeFormatId(video, videoFormat));
    writer.message(19, (context) {
      context.message(1, (client) {
        client.int32(16, bootstrap.clientName);
        client.string(17, bootstrap.clientVersion);
      });
      final token = poToken ?? bootstrap.poToken;
      if (token != null && token.isNotEmpty) context.bytes(2, token);
      if (playbackCookie != null && playbackCookie.isNotEmpty) context.bytes(3, playbackCookie);
    });

    return writer.toBytes();
  }

  static SabrMediaHeader decodeMediaHeader(Uint8List data) {
    final reader = ProtoReader(data);
    var headerId = 0;
    String? videoId;
    var itag = 0;
    var lastModified = 0;
    String? xtags;
    var startRange = 0;
    var compression = 0;
    var isInit = false;
    var sequence = 0;
    var startMs = 0;
    var durationMs = 0;
    var contentLength = 0;

    while (reader.hasRemaining) {
      final tag = reader.tag();
      switch (tag.field) {
        case 1:
          headerId = reader.varint();
        case 2:
          videoId = reader.string();
        case 3:
          itag = reader.varint();
        case 4:
          lastModified = reader.varint();
        case 5:
          xtags = reader.string();
        case 6:
          startRange = reader.varint();
        case 7:
          compression = reader.varint();
        case 8:
          isInit = reader.boolean();
        case 9:
          sequence = reader.varint();
        case 11:
          startMs = reader.varint();
        case 12:
          durationMs = reader.varint();
        case 13:
          final nested = reader.slice();
          while (nested.hasRemaining) {
            final sub = nested.tag();
            switch (sub.field) {
              case 1:
                itag = nested.varint();
              case 2:
                lastModified = nested.varint();
              case 3:
                xtags = nested.string();
              default:
                nested.skip(sub);
            }
          }
        case 14:
          contentLength = reader.varint();
        case 15:
          final nested = reader.slice();
          while (nested.hasRemaining) {
            final sub = nested.tag();
            nested.skip(sub);
          }
        default:
          reader.skip(tag);
      }
    }

    if (headerId < 0 || headerId > 255) throw SabrProtocolException('Invalid media header id $headerId');
    if (itag <= 0) throw const SabrProtocolException('Media header has no format id');
    return SabrMediaHeader(
      headerId: headerId,
      formatId: SabrFormatId(itag, lastModified: lastModified, xtags: xtags),
      videoId: videoId,
      startRange: startRange,
      compressionAlgorithm: compression,
      isInitSegment: isInit,
      sequenceNumber: sequence,
      startMs: startMs,
      durationMs: durationMs,
      contentLength: contentLength,
    );
  }

  static SabrFormatInitialization? decodeFormatInitialization(Uint8List data) {
    final reader = ProtoReader(data);
    SabrFormatId? formatId;
    int? endTimeMs;
    int? endSegment;
    int? durationMs;
    while (reader.hasRemaining) {
      final tag = reader.tag();
      switch (tag.field) {
        case 2:
          formatId = _readFormatId(reader.slice());
        case 3:
          endTimeMs = reader.varint();
        case 4:
          endSegment = reader.varint();
        case 9:
          durationMs = reader.varint();
        case 10:
          reader.varint();
        default:
          reader.skip(tag);
      }
    }
    final id = formatId;
    if (id == null) return null;
    return SabrFormatInitialization(
      formatId: id,
      endTimeMs: endTimeMs,
      endSegmentNumber: endSegment,
      durationMs: durationMs ?? endTimeMs,
    );
  }

  static SabrNextRequestPolicy decodeNextRequestPolicy(Uint8List data) {
    final reader = ProtoReader(data);
    var targetReadahead = 0;
    var maxSinceLast = 0;
    var backoff = 0;
    var minReadahead = 0;
    Uint8List? cookie;
    while (reader.hasRemaining) {
      final tag = reader.tag();
      switch (tag.field) {
        case 1:
          targetReadahead = reader.varint();
        case 3:
          maxSinceLast = reader.varint();
        case 4:
          backoff = reader.varint();
        case 5:
          minReadahead = reader.varint();
        case 7:
          cookie = reader.bytes(64 * 1024);
        default:
          reader.skip(tag);
      }
    }
    return SabrNextRequestPolicy(
      targetAudioReadaheadMs: targetReadahead,
      minAudioReadaheadMs: minReadahead,
      maxTimeSinceLastRequestMs: maxSinceLast,
      backoffTimeMs: backoff,
      playbackCookie: cookie,
    );
  }

  /// Returns the protection status code, where 3 means the server demands a
  /// fresh PO token before it will serve more media.
  static int decodeStreamProtectionStatus(Uint8List data) {
    final reader = ProtoReader(data);
    var status = 0;
    while (reader.hasRemaining) {
      final tag = reader.tag();
      if (tag.field == 1) {
        status = reader.varint();
      } else {
        reader.skip(tag);
      }
    }
    return status;
  }

  /// Redirect parts carry the edge URL the next request must target.
  static String? decodeRedirect(Uint8List data) {
    final reader = ProtoReader(data);
    String? url;
    while (reader.hasRemaining) {
      final tag = reader.tag();
      if (tag.field == 1) {
        url = reader.string(64 * 1024);
      } else {
        reader.skip(tag);
      }
    }
    return (url == null || url.isEmpty) ? null : url;
  }

  static String decodeError(Uint8List data) {
    final reader = ProtoReader(data);
    var code = 0;
    var message = '';
    while (reader.hasRemaining) {
      final tag = reader.tag();
      switch (tag.field) {
        case 1:
          code = reader.varint();
        case 2:
          message = reader.string(64 * 1024);
        default:
          reader.skip(tag);
      }
    }
    return message.isEmpty ? 'SABR error $code' : '$message ($code)';
  }

  static void _writeFormatId(ProtoWriter writer, SabrFormatId format) {
    writer.int32(1, format.itag);
    if (format.lastModified != 0) writer.int64(2, format.lastModified);
    final xtags = format.xtags;
    if (xtags != null && xtags.isNotEmpty) writer.string(3, xtags);
  }

  static SabrFormatId _readFormatId(ProtoReader reader) {
    var itag = 0;
    var lastModified = 0;
    String? xtags;
    while (reader.hasRemaining) {
      final tag = reader.tag();
      switch (tag.field) {
        case 1:
          itag = reader.varint();
        case 2:
          lastModified = reader.varint();
        case 3:
          xtags = reader.string();
        default:
          reader.skip(tag);
      }
    }
    return SabrFormatId(itag, lastModified: lastModified, xtags: xtags);
  }

  static void _writeBufferedRange(ProtoWriter writer, SabrBufferedRange range) {
    writer.message(1, (format) => _writeFormatId(format, range.formatId));
    if (range.startTimeMs != 0) writer.int64(2, range.startTimeMs);
    writer.int64(3, range.durationMs);
    writer.int32(4, range.startSegmentIndex);
    writer.int32(5, range.endSegmentIndex);
    writer.message(6, (timeRange) {
      if (range.startTimeMs != 0) timeRange.int64(1, range.startTimeMs);
      timeRange.int64(2, range.durationMs);
      timeRange.int32(3, 1000);
    });
  }

  static void _writeDiscardRange(ProtoWriter writer, SabrFormatId format) {
    writer.message(1, (id) => _writeFormatId(id, format));
    writer.int64(3, _discardSentinel);
    writer.int32(4, _discardSentinel);
    writer.int32(5, _discardSentinel);
    writer.message(6, (timeRange) {
      timeRange.int64(2, _discardSentinel);
      timeRange.int32(3, 1000);
    });
  }
}
