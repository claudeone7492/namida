import 'package:flutter_test/flutter_test.dart';

import 'package:namida/class/file_matcher.dart';
import 'package:namida/class/track_metadata_resolver.dart';
import 'package:namida/core/constants.dart';

void main() {
  group('TrackMetadataResolver.parseArtistAndTitle', () {
    test('splits a spaced dash', () {
      final result = TrackMetadataResolver.parseArtistAndTitle('Artist - Song');
      expect(result?.artist, 'Artist');
      expect(result?.title, 'Song');
    });

    test('supports unicode dashes', () {
      final result = TrackMetadataResolver.parseArtistAndTitle('Artist – Song');
      expect(result?.artist, 'Artist');
      expect(result?.title, 'Song');
    });

    test('keeps extra segments in the title', () {
      final result = TrackMetadataResolver.parseArtistAndTitle('Artist - Song - Remix');
      expect(result?.artist, 'Artist');
      expect(result?.title, 'Song - Remix');
    });

    test('keeps hyphens inside artist names', () {
      final result = TrackMetadataResolver.parseArtistAndTitle('T-Pain - Buy U a Drank');
      expect(result?.artist, 'T-Pain');
      expect(result?.title, 'Buy U a Drank');
    });

    test('rejects an ambiguous hyphenated name', () {
      expect(TrackMetadataResolver.parseArtistAndTitle('Jay-Z'), isNull);
    });

    test('strips a leading track number', () {
      final result = TrackMetadataResolver.parseArtistAndTitle('01 - Artist - Song');
      expect(result?.artist, 'Artist');
      expect(result?.title, 'Song');
    });

    test('rejects a version word when parsing an embedded title', () {
      expect(TrackMetadataResolver.parseArtistAndTitle('Song - Live'), isNull);
    });

    test('allows a version word in a filename', () {
      final result = TrackMetadataResolver.parseArtistAndTitle('Artist - Live', fromFilename: true);
      expect(result?.artist, 'Artist');
      expect(result?.title, 'Live');
    });
  });

  group('TrackMetadataResolver.resolve', () {
    test('resolves a missing artist from the filename', () {
      final result = TrackMetadataResolver.resolve(
        title: 'Song',
        artist: UnknownTags.LEGACY_ARTIST,
        filename: 'Artist - Song',
      );
      expect(result.artist, 'Artist');
      expect(result.title, 'Song');
    });

    test('resolves a missing artist from the embedded title', () {
      final result = TrackMetadataResolver.resolve(
        title: 'Artist - Song',
        artist: '',
        filename: 'random_file',
      );
      expect(result.artist, 'Artist');
      expect(result.title, 'Song');
    });

    test('fills a missing title from the filename', () {
      final result = TrackMetadataResolver.resolve(
        title: '',
        artist: 'Artist',
        filename: 'Song',
      );
      expect(result.artist, 'Artist');
      expect(result.title, 'Song');
    });

    test('removes a duplicated artist prefix from the title', () {
      final result = TrackMetadataResolver.resolve(
        title: 'Artist - Song',
        artist: 'Artist',
        filename: 'random_file',
      );
      expect(result.artist, 'Artist');
      expect(result.title, 'Song');
    });

    test('falls back to Upcoming Artists', () {
      final result = TrackMetadataResolver.resolve(
        title: 'Song - Live',
        artist: UnknownTags.LEGACY_ARTIST,
        filename: 'random_file',
      );
      expect(result.artist, UnknownTags.ARTIST);
      expect(result.title, 'Song - Live');
    });

    test('replaces a literal unknown title from the filename', () {
      final result = TrackMetadataResolver.resolve(
        title: 'Unknown Title',
        artist: 'Artist',
        filename: 'Artist - Song',
      );
      expect(result.artist, 'Artist');
      expect(result.title, 'Song');
    });

    test('replaces legacy unknown values from the filename', () {
      final result = TrackMetadataResolver.resolve(
        title: 'Unknown Title',
        artist: UnknownTags.LEGACY_ARTIST,
        filename: 'Artist - Song',
      );
      expect(result.artist, 'Artist');
      expect(result.title, 'Song');
    });
  });

  test('FileMatcher exposes the same filename resolution', () {
    final result = FileMatcher.getTitleAndArtistFromFilename('Artist - Song');
    expect(result.$1, 'Song');
    expect(result.$2, 'Artist');
  });
}
