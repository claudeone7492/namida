import 'package:flutter_test/flutter_test.dart';
import 'package:youtipie/class/thumbnail.dart';

void main() {
  test('mix builds best-quality-first ytimg urls', () {
    expect(YoutiPieVideoThumbnail.mix('CCHdMIEGaaM'), [
      'https://i.ytimg.com/vi/CCHdMIEGaaM/maxresdefault.jpg',
      'https://i.ytimg.com/vi/CCHdMIEGaaM/sddefault.jpg',
      'https://i.ytimg.com/vi/CCHdMIEGaaM/hqdefault.jpg',
      'https://i.ytimg.com/vi/CCHdMIEGaaM/mqdefault.jpg',
    ]);
  });

  test('mixLow builds cheap urls', () {
    expect(YoutiPieVideoThumbnail.mixLow('CCHdMIEGaaM'), [
      'https://i.ytimg.com/vi/CCHdMIEGaaM/mqdefault.jpg',
      'https://i.ytimg.com/vi/CCHdMIEGaaM/default.jpg',
    ]);
  });

  test('empty id yields no urls', () {
    expect(YoutiPieVideoThumbnail.mix(''), isEmpty);
    expect(YoutiPieVideoThumbnail.mixLow(''), isEmpty);
  });
}
