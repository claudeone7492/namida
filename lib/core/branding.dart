/// Single source of truth for every user-facing branding value.
///
/// Change [appName] here to rebrand the UI. The platform display names
/// (Android, iOS, macOS, Linux, Windows, MSIX) are kept in sync by running
/// `python3 scripts/sync_branding.py`.
class Branding {
  const Branding._();

  /// The name shown throughout the UI, notifications and system integrations.
  static const String appName = 'Boss';

  /// Lowercase identifier used for file names and protocols.
  static const String appId = 'boss';

  /// Brand name used before the rebrand. Kept only for data migration and
  /// translation patching.
  static const String legacyAppName = 'Namida';

  /// Where "share logs" sends reports. Leave empty to use the system share
  /// sheet instead of emailing the upstream maintainer.
  static const String supportEmail = String.fromEnvironment(
    'BOSS_SUPPORT_EMAIL',
    defaultValue: '',
  );

  /// New on-disk folder name for fresh installs.
  static const String storageFolderName = appName;

  /// Legacy on-disk folder name. Existing installs keep using it so their
  /// library, settings and backups remain readable after the rebrand.
  static const String legacyStorageFolderName = legacyAppName;

  /// Asset used as the home page wordmark. Upload `logo.png` to this path with
  /// `scripts/logo_receiver.py` (or replace the file manually).
  static const String wordmarkAsset = 'assets/logos/logo.png';

  /// Text shown when [wordmarkAsset] is missing or cannot be decoded.
  static const String wordmarkText = appName;

  /// Word typed out by the animated splash screen.
  static const String splashText = appName;
  static const Duration splashCharacterDelay = Duration(milliseconds: 110);
  static const Duration splashHoldDuration = Duration(milliseconds: 550);

  /// Replaces the upstream brand name inside strings that come from the
  /// translation files, so translated UI follows [appName] too.
  static String localize(String text) => text.replaceAll(
    RegExp('\\b${RegExp.escape(legacyAppName)}\\b', caseSensitive: false),
    appName,
  );

  // ---- Kora checkout (replaces the upstream Buy Me a Coffee link) ----

  /// Korapay publishable key. It is safe to ship in a client, but keep it out
  /// of the repository and pass it at build time:
  /// `flutter build apk --dart-define=KORA_PUBLIC_KEY=pk_live_...`
  static const String koraPublicKey = String.fromEnvironment(
    'KORA_PUBLIC_KEY',
    defaultValue: String.fromEnvironment('Kora_public_key', defaultValue: ''),
  );
  static const String koraTestPublicKey = String.fromEnvironment(
    'KORA_TEST_PUBLIC_KEY',
    defaultValue: String.fromEnvironment(
      'Kora_test_public_key',
      defaultValue: '',
    ),
  );

  /// Used for direct charge verification with the merchant API. Never send
  /// these to the checkout webview or log them.
  static const String koraSecretKey = String.fromEnvironment(
    'KORA_SECRET_KEY',
    defaultValue: String.fromEnvironment('Kora_secrete_key', defaultValue: ''),
  );
  static const String koraTestSecretKey = String.fromEnvironment(
    'KORA_TEST_SECRET_KEY',
    defaultValue: String.fromEnvironment(
      'Kora_test_secrete_key',
      defaultValue: '',
    ),
  );

  static const bool koraIsTestMode = bool.fromEnvironment(
    'KORA_IS_TEST_MODE',
    defaultValue: false,
  );

  static String get koraActivePublicKey =>
      (koraIsTestMode ? koraTestPublicKey : koraPublicKey).trim();

  /// Secret key for server-side charge verification. This is only used by the
  /// optional in-app verifier; a production deployment should proxy the call
  /// through its own backend instead of shipping this key in the client.
  static String get koraActiveSecretKey =>
      (koraIsTestMode ? koraTestSecretKey : koraSecretKey).trim();

  static const String koraApiBaseUrl = String.fromEnvironment(
    'KORA_API_BASE_URL',
    defaultValue: 'https://api.korapay.com/merchant/api/v1',
  );

  static const String koraCheckoutScriptUrl =
      'https://korablobstorage.blob.core.windows.net/modal-bucket/korapay-collections.min.js';
  static const String koraCurrency = String.fromEnvironment(
    'KORA_CURRENCY',
    defaultValue: 'NGN',
  );

  static const String koraCustomerName = String.fromEnvironment(
    'KORA_CUSTOMER_NAME',
    defaultValue: '$appName Supporter',
  );
  static const String koraCustomerEmail = String.fromEnvironment(
    'KORA_CUSTOMER_EMAIL',
    defaultValue: 'supporter@$appId.app',
  );

  /// Preset "buy me a coffee" amounts, in [koraCurrency] major units.
  static const List<int> koraSupportAmounts = [500, 1000, 2000, 5000, 10000];
  static const int koraDefaultAmount = 1000;

  static const String koraSupportTitle = 'Support $appName';
  static const String koraSupportSubtitle =
      'Support $appName with a one-time payment.';
  static const String koraSupportNarration = 'Support $appName';
  static const String koraPoweredBy = 'Powered by Kora';

  static const String koraContinue = 'Continue';
  static const String koraClose = 'Close';
  static const String koraTryAgain = 'Try again';
  static const String koraThankYouTitle = 'Thank you!';
  static const String koraThankYouMessage =
      'Your support means a lot to $appName.';
  static const String koraPendingTitle = 'Payment pending';
  static const String koraPendingMessage =
      'Your payment is being processed. You can close this screen once your bank confirms it.';
  static const String koraUnavailableTitle = 'Checkout unavailable';
  static const String koraUnavailableMessage = 'Please try again in a moment.';
  static const String koraNotConfiguredTitle = 'Kora checkout not configured';
  static const String koraNotConfiguredMessage =
      'Add your Kora live keys at build time:\n\nflutter build apk --dart-define=KORA_PUBLIC_KEY=pk_live_... --dart-define=KORA_SECRET_KEY=sk_live_...\n\nUse KORA_TEST_PUBLIC_KEY and KORA_TEST_SECRET_KEY with KORA_IS_TEST_MODE=true for test keys.';
  static const String koraOpening = 'Opening secure checkout…';
  static const String koraPayButton = 'Pay';
  static const String koraCompleteInWindow =
      'Complete the payment in the checkout window.';
  static const String koraLoadFailed =
      'Could not load the Kora checkout. Check your connection and try again.';
  static const String koraVerifying = 'Confirming payment…';
  static const String koraVerificationFailed =
      'We could not confirm the payment. No charge was recorded twice; retry or contact support if your bank shows a debit.';
  static const String koraVerificationNotConfigured =
      'Payment verification is not configured for this build.';

  static bool get isKoraConfigured => koraActivePublicKey.length == 48;
  static bool get isKoraVerificationConfigured =>
      koraActiveSecretKey.isNotEmpty;

  // ---- Opt-in bandwidth sharing ----

  static const String bandwidthConsentTitle = 'Share idle bandwidth';
  static const String bandwidthConsentBody =
      '$appName can share a small amount of unused internet bandwidth while you are not using the app. You earn rewards for what is shared.';
  static const String bandwidthConsentNote =
      'Sharing runs in the background with a visible notification. You can stop it at any time in Settings > Extras.';
  static const String bandwidthAccept = 'Accept';
  static const String bandwidthDecline = 'Not now';
  static const String bandwidthSettingTitle = 'Share idle bandwidth';
  static const String bandwidthSettingSubtitle =
      'Earn rewards from unused bandwidth';
  static const String bandwidthStatusStopped = 'Stopped';
  static const String bandwidthStatusConnecting = 'Connecting';
  static const String bandwidthStatusConnected = 'Connected';
  static const String bandwidthStatusError = 'Failed';
  static const String bandwidthBatteryTitle = 'Allow background sharing';
  static const String bandwidthBatterySubtitle =
      'Exempt $appName from battery optimisation so sharing can restart after a reboot.';

  // ---- In-app updates ----

  /// GitHub repository that hosts this fork's releases. Leave empty to disable
  /// the updater, so a rebranded build never offers the upstream app.
  static const String updateRepoOwner = String.fromEnvironment(
    'BOSS_UPDATE_REPO_OWNER',
    defaultValue: '',
  );
  static const String updateRepoName = String.fromEnvironment(
    'BOSS_UPDATE_REPO_NAME',
    defaultValue: '',
  );
  static const String updateRepoBetaName = String.fromEnvironment(
    'BOSS_UPDATE_REPO_BETA_NAME',
    defaultValue: '',
  );

  static bool get hasUpdateRepo =>
      updateRepoOwner.trim().isNotEmpty && updateRepoName.trim().isNotEmpty;
}
