import 'package:flutter/material.dart';

import 'package:namida/controller/navigator_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/ui/pages/kora_checkout_page.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

/// Entry point for the rebranded "buy me a coffee" flow.
class KoraCheckout {
  const KoraCheckout._();

  static Future<void> start({int? amount}) async {
    if (!Branding.isKoraConfigured || !Branding.isKoraVerificationConfigured) {
      await _showNotConfigured();
      return;
    }

    final selectedAmount = amount ?? await _pickAmount();
    if (selectedAmount == null) return;

    await NamidaNavigator.inst.navigateToRoot(
      KoraCheckoutPage(amount: selectedAmount),
    );
  }

  static Future<int?> _pickAmount() async {
    var selected = Branding.koraDefaultAmount;
    var confirmed = false;

    await NamidaNavigator.inst.navigateDialog(
      dialog: StatefulBuilder(
        builder: (context, setState) => CustomBlurryDialog(
          icon: Broken.coffee,
          title: Branding.koraSupportTitle,
          bodyText: Branding.koraSupportSubtitle,
          child: Wrap(
            spacing: 8.0,
            runSpacing: 8.0,
            alignment: WrapAlignment.center,
            children: Branding.koraSupportAmounts
                .map(
                  (amount) => ChoiceChip(
                    label: Text('${Branding.koraCurrency} $amount'),
                    selected: selected == amount,
                    onSelected: (_) => setState(() => selected = amount),
                  ),
                )
                .toList(),
          ),
          actions: [
            const CancelButton(),
            NamidaButton(
              text: Branding.koraContinue,
              onTap: () {
                confirmed = true;
                NamidaNavigator.inst.closeDialog();
              },
            ),
          ],
        ),
      ),
    );

    return confirmed ? selected : null;
  }

  static Future<void> _showNotConfigured() async {
    await NamidaNavigator.inst.navigateDialog(
      dialog: CustomBlurryDialog(
        icon: Broken.warning_2,
        title: Branding.koraNotConfiguredTitle,
        bodyText: Branding.koraNotConfiguredMessage,
        actions: [
          NamidaButton(
            text: 'OK',
            onTap: NamidaNavigator.inst.closeDialog,
          ),
        ],
      ),
    );
  }
}
