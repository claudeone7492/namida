import 'package:flutter_test/flutter_test.dart';
import 'package:namida/core/boss_artist.dart';
import 'package:namida/core/branding.dart';

void main() {
  test('accepts only the artist spelling ending in s', () {
    expect(BossArtist.isFeatured('BossBlingzs'), isTrue);
    expect(BossArtist.isFeatured('BossblingZs - Simmer Down'), isTrue);
    expect(BossArtist.isFeatured('BossBlingz, BossBlingzs'), isTrue);
    expect(BossArtist.isFeatured('BossBlingz'), isFalse);
    expect(BossArtist.isFeatured("BossBlingz's track"), isFalse);
    expect(BossArtist.isFeatured('BossBlingz s'), isFalse);
    expect(BossArtist.matchesVideoTitle('BossBlingz - Franklin Benjamin'), isFalse);
    expect(BossArtist.matchesVideoTitle('BossBlingzs - Locked Up'), isTrue);
    expect(BossArtist.matchesVideoTitle('BossBlingz / BossBlingzs - Song'), isTrue);
  });

  test('has six daily slots with Bossblingzs first and last', () {
    expect(Branding.dailyNotificationSlots.length, 6);
    expect(Branding.dailyNotificationSlots.first, (4, 0));
    expect(Branding.dailyNotificationSlots.last, (20, 45));
  });
}
