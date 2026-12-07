import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'proto_wire.dart';
import 'sabr_codec.dart';

class SabrAttestationRequired implements Exception {
  const SabrAttestationRequired();

  @override
  String toString() => 'SABR requires a fresh PO token';
}

class SabrMediaChunk {
  const SabrMediaChunk({
    required this.data,
    required this.startRange,
    required this.isInitialization,
    this.sequenceNumber,
    this.startMs,
    this.durationMs,
  });

  final Uint8List data;
  final int startRange;
  final bool isInitialization;
  final int? sequenceNumber;
  final int? startMs;
  final int? durationMs;

  int get endRange => startRange + data.length;
}

/// Pulls audio bytes over YouTube's server-side ABR protocol.
///
/// Each request posts a protobuf describing playback position and the formats
/// we want, and the response is a UMP stream of media headers and media parts.
/// Only the selected audio format is kept; the video format is explicitly
/// discarded so the server never spends bandwidth on it.
class SabrAudioStream {
  SabrAudioStream({
    required this.bootstrap,
    this.maxRequests = 400,
    this.maxRequestsWithoutProgress = 3,
    this.maxBackoff = const Duration(seconds: 30),
  });

  final SabrBootstrap bootstrap;
  final int maxRequests;
  final int maxRequestsWithoutProgress;
  final Duration maxBackoff;

  static const _defaultUserAgent =
      'com.google.android.apps.youtube.vr.oculus/1.62.27 (Linux; U; Android 12; en_US; Quest 3; Build/SQ3A.220605.009.A1) gzip';

  Stream<SabrMediaChunk> chunks() async* {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final reader = UmpReader();
    final headers = <int, SabrMediaHeader>{};
    final buffered = <SabrBufferedRange>[];
    var initialized = false;
    var playerTimeMs = 0;
    Uint8List? cookie;
    var requests = 0;
    var withoutProgress = 0;
    var endSegment = -1;
    var lastSequence = -1;
    var endpoint = bootstrap.serverAbrStreamingUrl;

    try {
      while (requests < maxRequests) {
        requests++;
        final body = SabrCodec.encodeRequest(
          bootstrap: bootstrap,
          playerTimeMs: playerTimeMs,
          initialized: initialized,
          bufferedRanges: buffered,
          playbackCookie: cookie,
        );

        final request = await client.postUrl(Uri.parse(endpoint));
        request.headers.contentType = ContentType('application', 'x-protobuf');
        request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.yt-ump');
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        request.headers.set(HttpHeaders.userAgentHeader, bootstrap.requestUserAgent ?? _defaultUserAgent);
        final origin = bootstrap.requestOrigin;
        if (origin != null) {
          request.headers.set('origin', origin);
          request.headers.set('referer', '$origin/');
        }
        request.headers.contentLength = body.length;
        request.add(body);

        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          await response.drain<void>();
          throw SabrProtocolException('SABR request failed with HTTP ${response.statusCode}');
        }

        var mediaBytes = 0;
        String? redirect;
        SabrNextRequestPolicy policy = const SabrNextRequestPolicy();

        await for (final chunk in response) {
          for (final part in reader.feed(chunk)) {
            switch (part.type) {
              case UmpPartType.mediaHeader:
                final header = SabrCodec.decodeMediaHeader(part.data);
                headers[header.headerId] = header;
              case UmpPartType.media:
                if (part.data.isEmpty) continue;
                final header = headers[part.data[0]];
                if (header == null) continue;
                if (header.formatId.itag != bootstrap.audioFormat.itag) continue;
                final payload = Uint8List.sublistView(part.data, 1);
                if (payload.isEmpty) continue;
                mediaBytes += payload.length;
                playerTimeMs = header.endMs;
                lastSequence = header.sequenceNumber;
                initialized = true;
                if (header.startRange > 0 && !header.isInitSegment) {
                  buffered.add(
                    SabrBufferedRange(
                      formatId: header.formatId,
                      startTimeMs: header.startMs,
                      durationMs: header.durationMs,
                      startSegmentIndex: header.sequenceNumber,
                      endSegmentIndex: header.sequenceNumber,
                    ),
                  );
                  if (buffered.length > 8) buffered.removeAt(0);
                }
                yield SabrMediaChunk(
                  data: payload,
                  startRange: header.startRange,
                  isInitialization: header.isInitSegment,
                  sequenceNumber: header.sequenceNumber,
                  startMs: header.startMs,
                  durationMs: header.durationMs,
                );
              case UmpPartType.formatInitializationMetadata:
                final init = SabrCodec.decodeFormatInitialization(part.data);
                if (init != null && init.formatId.itag == bootstrap.audioFormat.itag) {
                  final end = init.endSegmentNumber;
                  if (end != null) endSegment = end;
                }
              case UmpPartType.nextRequestPolicy:
                policy = SabrCodec.decodeNextRequestPolicy(part.data);
                final nextCookie = policy.playbackCookie;
                if (nextCookie != null && nextCookie.isNotEmpty) cookie = nextCookie;
              case UmpPartType.streamProtectionStatus:
                if (SabrCodec.decodeStreamProtectionStatus(part.data) == 3) {
                  throw const SabrAttestationRequired();
                }
              case UmpPartType.sabrError:
                throw SabrProtocolException(SabrCodec.decodeError(part.data));
              case UmpPartType.sabrRedirect:
                redirect = SabrCodec.decodeRedirect(part.data);
              case UmpPartType.endOfTrack:
                return;
            }
          }
        }

        if (redirect != null) {
          endpoint = redirect;
          continue;
        }

        if (endSegment >= 0 && lastSequence >= endSegment) return;

        if (mediaBytes == 0) {
          withoutProgress++;
          if (withoutProgress > maxRequestsWithoutProgress) {
            throw const SabrProtocolException('SABR produced no media');
          }
          final backoff = Duration(milliseconds: policy.backoffTimeMs.clamp(250, maxBackoff.inMilliseconds).toInt());
          await Future<void>.delayed(backoff);
        } else {
          withoutProgress = 0;
          if (policy.backoffTimeMs > 0) {
            await Future<void>.delayed(Duration(milliseconds: policy.backoffTimeMs.clamp(0, 2000).toInt()));
          }
        }
      }
    } finally {
      client.close(force: true);
    }
  }
}
