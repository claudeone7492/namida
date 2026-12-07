import 'package:namida/class/track.dart';
import 'package:namida/controller/indexer_controller.dart';
import 'package:namida/core/boss_catalog.dart';
import 'package:namida/core/constants.dart';

/// Registers metadata for the Bossblingzs notification catalog.
///
/// The catalog is notification-only: it is not added to the library or home
/// page. Remote tracks have no local tags, so this makes notification taps
/// display the song title and artist instead of the URL slug.
class BossCatalogController {
  const BossCatalogController._();

  static void registerTracks() => _registerMetadata();

  static void _registerMetadata() {
    for (final song in BossCatalog.songs) {
      if (song.source != BossSongSource.audiomack) continue;
      final path = song.audiomackPath!;
      if (Indexer.inst.externalTracksMappedByPath.containsKey(path)) continue;
      Indexer.inst.externalTracksMappedByPath[path] = kDummyExtendedTrack.copyWith(
        title: song.title,
        originalArtist: song.artist,
        artistsList: [song.artist],
        albumArtist: song.artist,
        albumArtistsList: [song.artist],
        originalGenre: 'Afrobeats',
        genresList: const ['Afrobeats'],
        durationMS: song.duration * 1000,
        path: path,
        format: 'Audiomack',
        hasNoEmbeddedArtwork: true,
        generatePathHash: false,
      );
    }
  }
}
