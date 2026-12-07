import 'package:flutter_test/flutter_test.dart';
import 'package:namida/class/track.dart';
import 'package:namida/core/boss_artist.dart';
import 'package:namida/core/boss_audiomack.dart';
import 'package:namida/core/boss_catalog.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/constants.dart';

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

  test('Audiomack catalog includes solo releases and guest appearances', () {
    expect(BossAudiomack.songs.length, 32);
    expect(BossAudiomack.songs.map((song) => song.id).toSet().length, 32);
    expect(BossAudiomack.songs.every((song) => song.duration > 0), isTrue);
    for (final song in BossAudiomack.songs) {
      final path = BossAudiomack.pathFor(song);
      expect(BossAudiomack.isBossAudiomackPath(path), isTrue);
      expect(BossAudiomack.idFromPath(path), song.id);
    }
  });

  test('notification catalog covers every playable platform', () {
    expect(BossCatalog.songs.length, 40);
    expect(BossCatalog.songs.map((song) => song.key).toSet().length, 40);
    expect(BossCatalog.songs.where((song) => song.source == BossSongSource.audiomack).length, 32);
    expect(BossCatalog.songs.where((song) => song.source == BossSongSource.youtube).length, 8);
    expect(BossCatalog.songs.any((song) => song.title == 'Murder' && song.artist.contains('Krook')), isTrue);
    expect(BossCatalog.songs.where((song) => song.artist.contains('Jay Field')).length, 2);
  });

  test('Jay Field alternate spelling is the only exception', () {
    final feelAlone = kDummyExtendedTrack.copyWith(
      title: 'I Feel alone',
      originalArtist: 'BossBlingz',
      artistsList: const ['Jay Field', 'BossBlingz'],
      generatePathHash: false,
    );
    final comeHome = kDummyExtendedTrack.copyWith(
      title: 'Come Home',
      originalArtist: 'BossBlingz',
      artistsList: const ['Jay Field', 'ThGron Da Weirdo', 'BossBlingz'],
      generatePathHash: false,
    );
    final unrelated = kDummyExtendedTrack.copyWith(
      title: 'Some Other Song',
      originalArtist: 'BossBlingz',
      artistsList: const ['BossBlingz'],
      generatePathHash: false,
    );
    expect(BossArtist.matchesTrack(feelAlone), isTrue);
    expect(BossArtist.matchesTrack(comeHome), isTrue);
    expect(BossArtist.matchesTrack(unrelated), isFalse);
  });
}
