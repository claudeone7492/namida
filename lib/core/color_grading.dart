import 'package:flutter/material.dart';

import 'package:namida/core/extensions.dart';

/// Luminance-preserving colour filters shared by themed artwork.
class ColorGrading {
  const ColorGrading._();

  static const _lumR = 0.2126, _lumG = 0.7152, _lumB = 0.0722;

  /// Recolours artwork into a [tint]-toned duotone while keeping its own shading.
  ///
  /// [strength] blends back toward the original colours, `1.0` leaves none of it.
  /// [opacity] rides in the alpha row instead of an [Opacity] layer.
  static ColorFilter duotone(
    Color tint, {
    double strength = 1.0,
    double opacity = 1.0,
    double darken = 0.5,
    double lighten = 0.72,
  }) {
    final dark = Color.lerp(tint, Colors.black, darken)!;
    final light = Color.lerp(tint, Colors.white, lighten)!;
    final s = strength.clampDouble(0.0, 1.0);
    final identity = 1 - s;

    List<double> row(
      double darkChannel,
      double lightChannel,
      int channelIndex,
    ) {
      final span = (lightChannel - darkChannel) * s;
      final values = [
        _lumR * span,
        _lumG * span,
        _lumB * span,
        0.0,
        darkChannel * 255 * s,
      ];
      values[channelIndex] += identity;
      return values;
    }

    return ColorFilter.matrix([
      ...row(dark.r, light.r, 0),
      ...row(dark.g, light.g, 1),
      ...row(dark.b, light.b, 2),
      0.0, 0.0, 0.0, opacity, 0.0, //
    ]);
  }

  /// Saturation, contrast and brightness grading applied after a duotone.
  static ColorFilter grade({
    double saturation = 1.0,
    double contrast = 1.0,
    double brightness = 1.0,
  }) {
    final inv = 1 - saturation;
    final r = _lumR * inv;
    final g = _lumG * inv;
    final b = _lumB * inv;
    final offset = ((1 - contrast) * 0.5 + (brightness - 1)) * 255;

    return ColorFilter.matrix([
      contrast * (r + saturation), contrast * g, contrast * b, 0.0, offset,
      contrast * r, contrast * (g + saturation), contrast * b, 0.0, offset,
      contrast * r, contrast * g, contrast * (b + saturation), 0.0, offset,
      0.0, 0.0, 0.0, 1.0, 0.0, //
    ]);
  }
}
