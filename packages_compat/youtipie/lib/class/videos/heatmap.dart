/// One column of YouTube's "most replayed" heatmap.
class YoutiPieHeatmapMarker {
  const YoutiPieHeatmapMarker({
    required this.start,
    required this.duration,
    required this.intensity,
  });

  final Duration start;
  final Duration duration;

  /// Normalised 0..1 — 1.0 is the most replayed moment of the video.
  final double intensity;

  @override
  String toString() => 'Heatmap(${start.inSeconds}s +${duration.inSeconds}s @ $intensity)';
}
