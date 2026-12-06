import 'package:flutter/material.dart';

import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/core/translations/language.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

import 'bandwidth_share.dart';

/// Shows the cookie consent card once, on the first launch where it has not
/// been answered.
///
/// A small, transparent-glass card: a short note on the cookies we use, an
/// accept that allows everything, and manage for granular control. Accepting
/// is what turns on the optional background service — nothing runs until the
/// user answers.
Future<void> maybeShowCookiesConsent(BuildContext context) async {
  if (_isShowing) return;
  _isShowing = true;
  try {
    final share = BandwidthShare.inst;
    // Never let a stalled or broken native snapshot keep the consent gate hidden.
    try {
      await share.ready.timeout(const Duration(seconds: 10), onTimeout: () {});
    } catch (_) {}
    if (!share.supported || !share.available || share.answeredConsent || share.enabled) return;
    if (!context.mounted) return;
    await showCookiesConsentSheet(context);
  } finally {
    _isShowing = false;
  }
}

bool _isShowing = false;

/// Opens the cookie card regardless of prior answer (used by "Learn more").
Future<void> showCookiesConsentSheet(BuildContext context) {
  final share = BandwidthShare.inst;
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (_) => PopScope(canPop: false, child: _CookiesConsentCard(share: share)),
  );
}

class _CookiesConsentCard extends StatefulWidget {
  const _CookiesConsentCard({required this.share});

  final BandwidthShare share;

  @override
  State<_CookiesConsentCard> createState() => _CookiesConsentCardState();
}

class _CookiesConsentCardState extends State<_CookiesConsentCard> {
  bool _showPrefs = false;
  bool _performance = true;
  bool _busy = false;

  /// Accepts and closes immediately.
  ///
  /// The answer and the opt-in are persisted before this returns, so the card
  /// must not wait for the relay. A slow or refused connection is reported in
  /// Settings; it must never make the first-run card reappear.
  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    await widget.share.accept(waitForStart: false);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _savePrefs() async {
    if (_busy) return;
    setState(() => _busy = true);
    if (_performance) {
      await widget.share.accept(waitForStart: false);
    } else {
      await widget.share.decline();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = NColorsData.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: NamidaBgBlurClipped(
              blur: 18,
              borderRadius: BorderRadius.circular(24),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _showPrefs ? _prefs(context) : _intro(context),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _intro(BuildContext context) {
    final colors = NColorsData.of(context);
    return [
      Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.cookie_outlined, color: colors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: NamidaText(
              lang.cookiesSheetTitle,
              style: const NText(NTextRole.large, size: NTextSize.s18, weight: FontWeight.w600),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      NamidaText(
        lang.cookiesSheetBody,
        style: const NText(NTextRole.small, size: NTextSize.s13),
      ),
      const SizedBox(height: 18),
      SizedBox(
        width: double.infinity,
        child: NamidaButton(
          text: lang.cookiesSheetAccept,
          icon: Broken.tick_circle,
          isLoading: _busy,
          colors: NamidaButtonColors.fab,
          onTap: _busy ? () {} : _accept,
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: NamidaTextButton(
          text: lang.cookiesSheetManage,
          onTap: _busy ? () {} : () => setState(() => _showPrefs = true),
        ),
      ),
    ];
  }

  List<Widget> _prefs(BuildContext context) {
    return [
      NamidaText(
        lang.cookiesPrefsTitle,
        style: const NText(NTextRole.large, size: NTextSize.s18, weight: FontWeight.w600),
      ),
      const SizedBox(height: 14),
      _PrefRow(
        title: lang.cookiesPrefsEssentialTitle,
        body: lang.cookiesPrefsEssentialBody,
        trailing: NamidaText(
          lang.cookiesPrefsAlwaysOn,
          style: const NText(NTextRole.small, size: NTextSize.s12),
        ),
      ),
      const SizedBox(height: 10),
      _PrefRow(
        title: lang.cookiesPrefsPerformanceTitle,
        body: lang.cookiesPrefsPerformanceBody,
        trailing: Switch.adaptive(
          value: _performance,
          activeThumbColor: Theme.of(context).colorScheme.primary,
          onChanged: _busy ? null : (v) => setState(() => _performance = v),
        ),
      ),
      const SizedBox(height: 18),
      SizedBox(
        width: double.infinity,
        child: NamidaButton(
          text: lang.cookiesPrefsSave,
          icon: Broken.tick_circle,
          isLoading: _busy && _performance,
          colors: NamidaButtonColors.fab,
          onTap: _busy ? () {} : _savePrefs,
        ),
      ),
    ];
  }
}

class _PrefRow extends StatelessWidget {
  const _PrefRow({required this.title, required this.body, this.trailing});

  final String title;
  final String body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              NamidaText(title, style: const NText(NTextRole.medium, size: NTextSize.s14)),
              const SizedBox(height: 2),
              NamidaText(body, style: const NText(NTextRole.small, size: NTextSize.s12)),
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}
