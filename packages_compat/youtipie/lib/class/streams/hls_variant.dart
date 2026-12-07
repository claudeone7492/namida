class HlsVariant {
  const HlsVariant({required this.height, required this.bandwidth, this.uri});

  final int height, bandwidth;

  /// Media playlist uri for this variant, taken from the master it was parsed from.
  final String? uri;
}

class HlsMasterPlaylist {
  const HlsMasterPlaylist({this.variants = const [], this.rawText});

  final List<HlsVariant> variants;

  /// Original playlist text, used when a variant carries no uri.
  final String? rawText;

  /// A master playlist that advertises exactly one variant, so players stop
  /// probing every rendition of a live stream.
  String buildSingleVariantMaster(HlsVariant variant) {
    final uri = variant.uri;
    if (uri == null) return rawText ?? '#EXTM3U\n';
    final bandwidth = variant.bandwidth > 0 ? variant.bandwidth : 1;
    final resolution = variant.height > 0 ? ',RESOLUTION=0x${variant.height}' : '';
    return '#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=$bandwidth$resolution\n$uri\n';
  }
}
