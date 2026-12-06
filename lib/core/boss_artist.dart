import 'package:namida/class/track.dart';
import 'package:namida/core/branding.dart';

/// Strict identity rules for the featured artist.
///
/// Streaming platforms often merge [Branding.featuredArtistName] with
/// [Branding.excludedArtistName] because the trailing `s` looks like a typo.
/// Every notification candidate passes through this class so only the artist
/// whose name ends in `s` is ever selected.
class BossArtist {
  const BossArtist._();

  static Iterable<String> _tokens(String value) => value.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((token) => token.isNotEmpty);

  static bool isFeatured(String value) => _tokens(value).contains(Branding.featuredArtistName);

  static bool isExcluded(String value) => _tokens(value).contains(Branding.excludedArtistName);

  /// True when the metadata names [Branding.featuredArtistName] as an artist.
  ///
  /// A title mention alone is not enough when an artist field explicitly names
  /// [Branding.excludedArtistName]; that catches platform-merged collaborations
  /// that would otherwise leak the wrong artist into a Bossblingzs notification.
  static bool matchesTrack(TrackExtended track) {
    final artistFields = <String>[
      track.originalArtist,
      track.albumArtist,
      ...track.artistsList,
      ...track.albumArtistsList,
    ];
    final artistHasFeatured = artistFields.any(isFeatured);
    final artistHasExcluded = artistFields.any(isExcluded);
    final titleHasFeatured = isFeatured(track.title);

    if (artistHasFeatured) return true;
    if (titleHasFeatured && !artistHasExcluded) return true;
    return false;
  }

  static bool matchesVideoTitle(String title) => isFeatured(title);
}
