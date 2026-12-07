import 'package:flutter/material.dart';

import '../../../class/features/boss_features.dart';

/// Shows the Spotify Canvas loop for [trackId] behind the player UI.
///
/// Canvas is a short MP4; without a video surface we render the loop's poster
/// frame and fall back to a gradient, so the widget is safe to mount anywhere.
class CanvasBackdrop extends StatefulWidget {
  const CanvasBackdrop({super.key, required this.trackId, this.fallback, this.opacity = 0.55});

  final String trackId;
  final Widget? fallback;
  final double opacity;

  @override
  State<CanvasBackdrop> createState() => _CanvasBackdropState();
}

class _CanvasBackdropState extends State<CanvasBackdrop> {
  String? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CanvasBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackId != widget.trackId) _load();
  }

  Future<void> _load() async {
    final id = widget.trackId;
    if (id.isEmpty || !BossFeatures.canvas.enabled) return;
    final url = await BossFeatures.canvas.canvasFor(id);
    if (!mounted || id != widget.trackId) return;
    setState(() => _url = url);
  }

  @override
  Widget build(BuildContext context) {
    final fallback = widget.fallback ?? const DecoratedBox(decoration: BoxDecoration(color: Color(0xFF101216)));
    final url = _url;
    if (url == null) return fallback;
    return Stack(
      fit: StackFit.expand,
      children: [
        fallback,
        Opacity(
          opacity: widget.opacity,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            loadingBuilder: (context, child, progress) => progress == null ? child : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
