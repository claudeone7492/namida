import 'package:flutter/material.dart';

import 'package:namida/controller/navigator_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/extensions.dart';
import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

/// Support screen, matching the layout and wording used by Zangetsu.
class SupportPage extends StatelessWidget {
  const SupportPage({super.key, required this.onSupport});

  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) {
    final colors = NColorsData.of(context);
    return BackgroundWrapper(
      child: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                const SizedBox(width: 4.0),
                IconButton(
                  onPressed: NamidaNavigator.inst.popRoot,
                  icon: const Icon(Broken.arrow_left_2, size: 24.0),
                ),
                const SizedBox(width: 4.0),
                Expanded(
                  child: NamidaText(
                    Branding.supportTitle,
                    style: NText.medium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
                children: [
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: colors.primary.withOpacityExt(0.12),
                        borderRadius: BorderRadius.circular(24.0),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        Broken.heart,
                        color: colors.primary,
                        size: 40,
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  NamidaText(
                    Branding.supportHeading,
                    style: const NText(.large, size: .s22),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  NamidaText(
                    Branding.supportBlurb,
                    style: const NText(.medium, size: .s15),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  Center(
                    child: _SupportButton(
                      label: Branding.buyMeACoffee,
                      onTap: onSupport,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportButton extends StatelessWidget {
  const _SupportButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const background = Color(0xFFFFDD00);
    const foreground = Color(0xFF13110A);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14.0),
        onTap: onTap,
        child: Container(
          height: 54,
          padding: const EdgeInsets.symmetric(horizontal: 28.0),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14.0),
            boxShadow: [
              BoxShadow(
                color: background.withOpacityExt(0.3),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Broken.coffee, color: foreground, size: 22),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  letterSpacing: -0.2,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
