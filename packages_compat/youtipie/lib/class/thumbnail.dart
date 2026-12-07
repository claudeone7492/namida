class YoutiPieThumbnail {
  const YoutiPieThumbnail({required this.url, this.width = 0, this.height = 0});
  final String url;
  final int width, height;

  static List<YoutiPieThumbnail> listFromMap(Object? value) => (value as List<Object?>?)
      ?.cast<Map<Object?, Object?>>()
      .map((item) => YoutiPieThumbnail(url: item['url'] as String, width: item['width'] as int? ?? 0, height: item['height'] as int? ?? 0))
      .toList() ?? const [];

  Map<String, Object?> toMap() => {'url': url, 'width': width, 'height': height};
}

/// Thumbnail URLs for a video id, best quality first.
///
/// The downloader walks the list and stops at the first URL that returns an
/// image, so the order matters: `maxresdefault` is 1280x720 but only exists for
/// videos uploaded at that size, `hqdefault` always exists.
abstract final class YoutiPieVideoThumbnail {
  static List<String> mixLow(String id) {
    if (id.isEmpty) return const [];
    return [
      'https://i.ytimg.com/vi/$id/mqdefault.jpg',
      'https://i.ytimg.com/vi/$id/default.jpg',
    ];
  }

  static List<String> mix(String id) {
    if (id.isEmpty) return const [];
    return [
      'https://i.ytimg.com/vi/$id/maxresdefault.jpg',
      'https://i.ytimg.com/vi/$id/sddefault.jpg',
      'https://i.ytimg.com/vi/$id/hqdefault.jpg',
      'https://i.ytimg.com/vi/$id/mqdefault.jpg',
    ];
  }
}
