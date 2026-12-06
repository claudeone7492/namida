import 'package:flutter/material.dart';

import 'package:namida/controller/current_color.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/color_grading.dart';
import 'package:namida/core/extensions.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/core/utils.dart';

/// Home page wordmark. Prefers the uploaded [Branding.wordmarkAsset] logo and
/// falls back to the text name when the asset is not available.
///
/// The logo is duotoned from the current song colour, then blended with the
/// song palette. A light/dark theme swap re-grades it, and the switcher fades
/// between colours when the playing track changes.
class BrandWordmark extends StatelessWidget {
  final double height;
  final Alignment alignment;

  const BrandWordmark({
    super.key,
    this.height = 44.0,
    this.alignment = Alignment.centerLeft,
  });

  @override
  Widget build(BuildContext context) {
    return Obx((context) {
      final currentColor = CurrentColor.inst.color;
      final palette = CurrentColor.inst.palette;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final baseColor = currentColor.a > 0.0
          ? currentColor
          : NColorsData.of(context).primary;

      final tint = isDark
          ? Color.lerp(baseColor, Colors.white, 0.22)!
          : Color.lerp(baseColor, Colors.black, 0.12)!;
      final gradientColors = _gradientColors(baseColor, palette, isDark);
      final signature =
          '${baseColor.intValue}_${palette.take(4).map((c) => c.intValue).join('_')}_$isDark';

      final logo = Image.asset(
        Branding.wordmarkAsset,
        height: height,
        fit: BoxFit.contain,
        alignment: alignment,
        filterQuality: FilterQuality.high,
        errorBuilder: (context, error, stackTrace) => NamidaText(
          Branding.wordmarkText,
          style: const NText(.large, size: .s32),
          color: NColors.fixed(Colors.white),
        ),
      );

      final tinted = ColorFiltered(
        colorFilter: ColorGrading.grade(
          saturation: isDark ? 1.12 : 1.06,
          contrast: isDark ? 1.05 : 1.02,
          brightness: isDark ? 1.06 : 0.98,
        ),
        child: ShaderMask(
          blendMode: BlendMode.modulate,
          shaderCallback: (bounds) => LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ).createShader(bounds),
          child: ColorFiltered(
            colorFilter: ColorGrading.duotone(
              tint,
              strength: isDark ? 0.92 : 0.86,
              darken: isDark ? 0.45 : 0.55,
              lighten: isDark ? 0.78 : 0.62,
            ),
            child: logo,
          ),
        ),
      );

      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (currentChild, previousChildren) => Stack(
          alignment: alignment,
          children: [
            ...previousChildren,
            if (currentChild != null) currentChild,
          ],
        ),
        child: KeyedSubtree(key: ValueKey(signature), child: tinted),
      );
    });
  }

  List<Color> _gradientColors(Color current, List<Color> palette, bool isDark) {
    final colors = <Color>[current];
    for (final color in palette) {
      if (colors.length >= 3) break;
      if (color.a <= 0.0) continue;
      if (colors.any((c) => c.intValue == color.intValue)) continue;
      colors.add(color);
    }
    if (colors.length == 1) {
      colors.add(
        Color.lerp(current, isDark ? Colors.white : Colors.black, 0.35)!,
      );
    }
    return colors
        .map(
          (c) => Color.lerp(
            c,
            isDark ? Colors.white : Colors.black,
            isDark ? 0.30 : 0.10,
          )!,
        )
        .toList();
  }
}
