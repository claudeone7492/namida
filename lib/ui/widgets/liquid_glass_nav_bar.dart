import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'package:namida/controller/settings_controller.dart';
import 'package:namida/core/enums.dart';
import 'package:namida/core/extensions.dart';
import 'package:namida/core/liquid_nav_glass.dart';
import 'package:namida/core/namida_converter_ext.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/core/utils.dart';
import 'package:namida/ui/widgets/library_tab_variant_chip.dart';

/// Boss's floating liquid-glass bottom navigation.
///
/// The tabs, selection and variant popups are still owned by [MainPage]; this
/// widget only renders them through the same glass material Zangetsu uses.
class LiquidGlassNavBar extends StatelessWidget {
  const LiquidGlassNavBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
  });

  final List<LibraryTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  @override
  Widget build(BuildContext context) {
    final colors = NColorsData.of(context);
    final hideLabels = tabs.length >= 8;
    final quality =
        defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS
        ? GlassQuality.premium
        : GlassQuality.standard;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8.0),
        child: GlassTabBar.bottom(
          tabs: [
            for (final tab in tabs)
              GlassTab(
                icon: _GlassTabIcon(tab: tab),
                label: hideLabels ? null : tab.toShortText(),
                semanticLabel: tab.toText(),
              ),
          ],
          selectedIndex: selectedIndex,
          onTabSelected: onTabSelected,
          horizontalPadding: 4,
          verticalPadding: 0,
          barHeight: 64,
          barBorderRadius: 32,
          tabPadding: const EdgeInsets.symmetric(horizontal: 2),
          iconSize: 22,
          labelFontSize: hideLabels ? 0.01 : 10,
          iconLabelSpacing: 4,
          quality: quality,
          backgroundQuality: quality,
          settings: liquidNavGlassSettings(colors.primary),
          indicatorColor: colors.primary.withOpacityExt(0.14),
          selectedIconColor: colors.primary,
          unselectedIconColor: colors.icon,
          selectedLabelColor: colors.textMedium,
          unselectedLabelColor: colors.textSmall.withOpacityExt(0.8),
          indicatorExpansion: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 8,
          ),
          magnification: 1.08,
        ),
      ),
    );
  }
}

class _GlassTabIcon extends StatelessWidget {
  const _GlassTabIcon({required this.tab});

  final LibraryTab tab;

  @override
  Widget build(BuildContext context) {
    return ObxO(
      rx: settings.includeVideos,
      builder: (context, includeVideos) {
        final variants = tab.availableVariants(includeVideos);
        final hasMenu = variants.isNotEmpty || tab.hasSectionsMenu;
        final icon = Icon(tab.toIcon(), size: 22.0);
        if (!hasMenu) return icon;
        return LibraryTabVariantsPopup(
          tab: tab,
          variants: variants,
          openOnTap: false,
          child: icon,
        );
      },
    );
  }
}
