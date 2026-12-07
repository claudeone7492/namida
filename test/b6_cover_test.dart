import "dart:math" as math;
import "dart:typed_data";
import "package:flutter_test/flutter_test.dart";
import "package:namida/class/acoustic_fingerprint.dart";
import "package:namida/class/tracklist_importer.dart";

Int16List tone(List<double> freqs, {int seconds = 4, double gain = 0.5, double detune = 1.0}) {
  const rate = 8000;
  final samples = Int16List(rate * seconds);
  for (var i = 0; i < samples.length; i++) {
    var v = 0.0;
    for (final f in freqs) {
      v += math.sin(2 * math.pi * f * detune * i / rate);
    }
    v = v / freqs.length * gain;
    samples[i] = (v * 32767).clamp(-32768, 32767).toInt();
  }
  return samples;
}

void main() {
  test("same recording matches, different one does not", () {
    final a = AcousticFingerprint.fromPcm16(tone([440, 880]));
    final b = AcousticFingerprint.fromPcm16(tone([440, 880]));
    final c = AcousticFingerprint.fromPcm16(tone([300, 1500]));
    expect(a.frames.length, greaterThan(10));
    expect(a.similarity(b), greaterThan(0.95));
    expect(a.matches(b), isTrue);
    expect(a.similarity(c), lessThan(0.72));
    expect(a.matches(c), isFalse);
  });

  test("parses exported track lists", () {
    const csv = "Artist,Title\nDaft Punk,One More Time\n\"Simon, Paul\",Graceland";
    final fromCsv = TrackListImporter.parse(csv);
    expect(fromCsv.length, 2);
    expect(fromCsv.first.artist, "Daft Punk");
    expect(fromCsv.first.title, "One More Time");
    expect(fromCsv.last.artist, "Simon, Paul");

    final fromDash = TrackListImporter.parse("1. Radiohead - Creep\nBurial\n");
    expect(fromDash.length, 2);
    expect(fromDash.first.artist, "Radiohead");
    expect(fromDash.first.title, "Creep");
    expect(fromDash.last.artist, isNull);

    final fromM3u = TrackListImporter.parse("#EXTM3U\n#EXTINF:213,Portishead - Roads\n/x.flac\n");
    expect(fromM3u.single.artist, "Portishead");
    expect(fromM3u.single.title, "Roads");
  });
}
