import 'dart:math' as math;
import 'dart:typed_data';

/// A content-based fingerprint for local audio, used when text matching fails.
///
/// Frames of PCM are reduced to per-band energy, and each frame is stored as
/// the sign of the energy change against the previous frame. Two copies of the
/// same recording produce near-identical frame hashes; different recordings do
/// not, which is enough to disambiguate a missing file from its siblings.
class AcousticFingerprint {
  const AcousticFingerprint(this.frames);

  /// One 32-bit hash per analysis frame, in time order.
  final List<int> frames;

  static const sampleRate = 8000;
  static const frameSize = 1024;
  static const hop = 512;
  static const bands = 32;

  static final List<double> _bandFreqs = List<double>.generate(
    bands,
    (i) => 120.0 * math.pow(1.12, i).toDouble(),
  );

  static AcousticFingerprint fromPcm16(Int16List samples) {
    if (samples.length < frameSize * 2) return const AcousticFingerprint([]);
    final energies = <List<double>>[];
    for (var start = 0; start + frameSize <= samples.length; start += hop) {
      final band = List<double>.filled(bands, 0);
      for (var b = 0; b < bands; b++) {
        final omega = 2 * math.pi * _bandFreqs[b] / sampleRate;
        final cosW = math.cos(omega);
        final coeff = 2 * cosW;
        double s0 = 0, s1 = 0, s2 = 0;
        for (var n = 0; n < frameSize; n++) {
          s0 = samples[start + n] / 32768.0 + coeff * s1 - s2;
          s2 = s1;
          s1 = s0;
        }
        final power = s1 * s1 + s2 * s2 - coeff * s1 * s2;
        band[b] = math.log(1 + power.abs());
      }
      energies.add(band);
    }

    final frames = <int>[];
    for (var f = 1; f < energies.length; f++) {
      var hash = 0;
      for (var b = 0; b < bands; b++) {
        if (energies[f][b] > energies[f - 1][b]) hash |= 1 << b;
      }
      frames.add(hash);
    }
    return AcousticFingerprint(frames);
  }

  /// Fraction of frames whose hash is within [tolerance] bits of [other].
  double similarity(AcousticFingerprint other, {int tolerance = 6}) {
    final length = math.min(frames.length, other.frames.length);
    if (length == 0) return 0;
    var matches = 0;
    for (var i = 0; i < length; i++) {
      final diff = frames[i] ^ other.frames[i];
      if (_popCount(diff) <= tolerance) matches++;
    }
    return matches / length;
  }

  bool matches(AcousticFingerprint other, {double threshold = 0.72, int tolerance = 6}) =>
      similarity(other, tolerance: tolerance) >= threshold;

  static int _popCount(int value) {
    var count = 0;
    var v = value;
    while (v != 0) {
      v &= v - 1;
      count++;
    }
    return count;
  }
}
