import 'package:flutter/material.dart';

import 'package:namida/controller/bandwidth_share_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/extensions.dart';
import 'package:namida/core/ntheme.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

/// First-run consent for opt-in bandwidth sharing.
///
/// Shown once, only on Android and only when the build carries a Proxies.sx
/// key. Accepting records the opt-in and starts sharing; declining records the
/// answer so the sheet never nags again. Both answers can be revisited from
/// Settings > Extras.
Future<void> maybeShowBandwidthConsent(BuildContext context) async {
  final share = BandwidthShareController.inst;
  await share.ensureLoaded();
  if (!context.mounted) return;
  if (!share.supported || !share.available || share.answeredConsent) return;

  final accepted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const BandwidthConsentDialog(),
  );

  if (accepted == true) {
    await share.enable();
  } else {
    await share.markAnswered();
  }
}

class BandwidthConsentDialog extends StatelessWidget {
  const BandwidthConsentDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = NColorsData.of(context);
    return Dialog(
      backgroundColor: colors.dialogBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24.0.multipliedRadius),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.wifi_tethering_rounded,
                    color: colors.primary,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NamidaText(
                      Branding.bandwidthConsentTitle,
                      style: const NText(.large, size: .s20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              NamidaText(
                Branding.bandwidthConsentBody,
                style: const NText(.medium, size: .s13),
              ),
              const SizedBox(height: 10),
              NamidaText(
                Branding.bandwidthConsentNote,
                style: const NText(.small, size: .s11),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  NamidaTextButton(
                    text: Branding.bandwidthDecline,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 8),
                  NamidaButton(
                    text: Branding.bandwidthAccept,
                    colors: NamidaButtonColors.saturated,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
