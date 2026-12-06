import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Shared glass material for Boss's floating bottom navigation.
///
/// [tint] is the current theme accent (0..1 in the original Zangetsu helper,
/// but here it is the actual accent colour), [extraBlur] softens the backdrop
/// and [glassVisibility] darkens the material when the user needs more
/// contrast over bright artwork.
LiquidGlassSettings liquidNavGlassSettings(
  Color tint, {
  bool extraBlur = true,
  double glassVisibility = 0,
}) {
  final shade = glassVisibility.isFinite
      ? glassVisibility.clamp(0.0, 1.0)
      : 0.0;
  return LiquidGlassSettings(
    glassColor: Color.lerp(
      tint.withValues(alpha: 0.12),
      Colors.black.withValues(alpha: 0.72),
      shade,
    )!,
    bodyMode: GlassBodyMode.clear,
    blur: extraBlur ? 3 : 0.6,
    thickness: 26,
    chromaticAberration: 0,
    lightIntensity: 0.16,
    refractiveIndex: 1.24,
    saturation: 1.15,
    ambientStrength: 0.06,
    fresnelStrength: 0.55,
    glowIntensity: 0.12,
    rimShade: 0.45,
    rimShadeEnds: 0.1,
    rimLight: 0.12,
    bodyShade: 0.12,
  );
}
