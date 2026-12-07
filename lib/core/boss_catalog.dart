import 'package:namida/core/boss_audiomack.dart';

enum BossSongSource { audiomack, youtube }

/// One song in the complete Bossblingzs notification list.
///
/// Audiomack entries resolve a fresh full-length stream at playback time.
/// YouTube entries use the app's existing in-app YouTube player.
class BossSong {
  final String key;
  final String title;
  final String artist;
  final int duration;
  final BossSongSource source;
  final String? audiomackPath;
  final String? youtubeId;
  final String? artUrl;

  const BossSong({
    required this.key,
    required this.title,
    required this.artist,
    required this.duration,
    required this.source,
    this.audiomackPath,
    this.youtubeId,
    this.artUrl,
  });

  String? get artworkUrl =>
      artUrl ?? (youtubeId != null ? 'https://i.ytimg.com/vi/$youtubeId/hqdefault.jpg' : null);

  factory BossSong.fromAudiomack(BossAudiomackSong song) {
    return BossSong(
      key: 'audiomack:${song.id}',
      title: song.title,
      artist: song.artist,
      duration: song.duration,
      source: BossSongSource.audiomack,
      audiomackPath: BossAudiomack.pathFor(song),
      artUrl: BossAudiomack.artUrlFor(song.id),
    );
  }
}

/// Every known full-length Bossblingzs release, across platforms.
class BossCatalog {
  const BossCatalog._();

  static final List<BossSong> songs = [
    ...BossAudiomack.songs.map(BossSong.fromAudiomack),
    const BossSong(
      key: 'yt:PHkZZkqPM7Y',
      title: 'chasing phantoms',
      artist: 'Bossblingzs feat. Monzy Alumzy',
      duration: 192,
      source: BossSongSource.youtube,
      youtubeId: 'PHkZZkqPM7Y',
    ),
    const BossSong(
      key: 'yt:yWytkucwfsw',
      title: "Incase you didn't know Remix (cover)",
      artist: 'Bossblingzs',
      duration: 202,
      source: BossSongSource.youtube,
      youtubeId: 'yWytkucwfsw',
    ),
    const BossSong(
      key: 'yt:T7ftMMIsjtk',
      title: 'Locked Up',
      artist: 'Bossblingzs',
      duration: 171,
      source: BossSongSource.youtube,
      youtubeId: 'T7ftMMIsjtk',
    ),
    const BossSong(
      key: 'yt:vNZffEYkZ5Y',
      title: 'What Should I Do',
      artist: 'Bossblingzs',
      duration: 170,
      source: BossSongSource.youtube,
      youtubeId: 'vNZffEYkZ5Y',
    ),
    const BossSong(
      key: 'yt:9gqRJgC9qCo',
      title: r'$ee ¥ou ¥gain',
      artist: 'Bossblingzs',
      duration: 240,
      source: BossSongSource.youtube,
      youtubeId: '9gqRJgC9qCo',
    ),
    const BossSong(
      key: 'yt:95Fq7xAyDNM',
      title: 'Murder',
      artist: 'Krook (prod. Bossblingzs)',
      duration: 215,
      source: BossSongSource.youtube,
      youtubeId: '95Fq7xAyDNM',
    ),
    const BossSong(
      key: 'yt:lootpyljDxI',
      title: 'I Feel alone',
      artist: 'Jay Field feat. BossBlingz',
      duration: 201,
      source: BossSongSource.youtube,
      youtubeId: 'lootpyljDxI',
    ),
    const BossSong(
      key: 'yt:mqytx145SOY',
      title: 'Come Home',
      artist: 'Jay Field feat. ThGron Da Weirdo & BossBlingz',
      duration: 170,
      source: BossSongSource.youtube,
      youtubeId: 'mqytx145SOY',
    ),
  ];
}
