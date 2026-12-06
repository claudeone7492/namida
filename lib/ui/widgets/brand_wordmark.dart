import 'package:flutter/material.dart';

import 'package:namida/core/branding.dart';
import 'package:namida/core/ntheme.dart';

/// Home page wordmark. Prefers the uploaded [Branding.wordmarkAsset] logo and
/// falls back to the text name when the asset is not available.
class BrandWordmark extends StatelessWidget {
  final double height;
  final Alignment alignment;

  const BrandWordmark({
    super.key,
    this.height = 34.0,
    this.alignment = Alignment.centerLeft,
  });

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      Branding.wordmarkAsset,
      height: height,
      fit: BoxFit.contain,
      alignment: alignment,
      filterQuality: FilterQuality.high,
      errorBuilder: (context, error, stackTrace) => NamidaText(
        Branding.wordmarkText,
        style: const NText(.large, size: .s32),
      ),
    );
  }
}
