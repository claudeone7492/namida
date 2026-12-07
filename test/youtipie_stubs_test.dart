import 'package:flutter_test/flutter_test.dart';
import 'package:youtipie/youtipie.dart';

void main() {
  group('HlsMasterPlaylist.buildSingleVariantMaster', () {
    test('emits one stream-inf entry for the picked variant', () {
      const master = HlsMasterPlaylist(
        variants: [
          HlsVariant(height: 720, bandwidth: 2500000, uri: 'https://example.com/720.m3u8'),
          HlsVariant(height: 360, bandwidth: 800000, uri: 'https://example.com/360.m3u8'),
        ],
        rawText: '#EXTM3U\n',
      );

      final text = master.buildSingleVariantMaster(master.variants.first);

      expect(text, startsWith('#EXTM3U\n'));
      expect(text, contains('#EXT-X-STREAM-INF:BANDWIDTH=2500000,RESOLUTION=0x720'));
      expect(text, contains('https://example.com/720.m3u8'));
      expect(text, isNot(contains('360.m3u8')));
    });

    test('falls back to the original playlist when the variant has no uri', () {
      const master = HlsMasterPlaylist(
        variants: [HlsVariant(height: 720, bandwidth: 2500000)],
        rawText: '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=2500000\nhttps://example.com/original.m3u8\n',
      );

      expect(master.buildSingleVariantMaster(master.variants.first), master.rawText);
    });
  });

  group('YoutiPie.cipher', () {
    test('reports unprepared until a solver is installed', () {
      expect(YoutiPie.cipher.jsPlayerVersion, isNull);
      expect(YoutiPie.cipher.signatureTimestamp, isNull);
      expect(YoutiPie.cipher.didFailedToExtractJsCode, isFalse);
      expect(YoutiPie.cipher.sawCipheredFormats, isFalse);
    });
  });

  group('YoutiPie session', () {
    test('resetSession records the timestamp', () async {
      expect(YoutiPie.lastSessionReset, isNull);
      await YoutiPie.resetSession();
      expect(YoutiPie.lastSessionReset, isNotNull);
    });
  });
}
