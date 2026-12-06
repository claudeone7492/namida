import 'package:namida/controller/navigator_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/ui/pages/kora_checkout_page.dart';
import 'package:namida/ui/pages/support_page.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

/// Entry point for the rebranded "buy me a coffee" flow.
class KoraCheckout {
  const KoraCheckout._();

  static Future<void> start({int? amount}) async {
    if (amount == null) {
      await NamidaNavigator.inst.navigateToRoot(
        SupportPage(
          onSupport: () => start(amount: Branding.koraDefaultAmount),
        ),
      );
      return;
    }

    if (!Branding.isKoraConfigured || !Branding.isKoraVerificationConfigured) {
      await _showNotConfigured();
      return;
    }

    await NamidaNavigator.inst.navigateToRoot(
      KoraCheckoutPage(amount: amount),
    );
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
