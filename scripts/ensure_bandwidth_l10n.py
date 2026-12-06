#!/usr/bin/env python3
"""Add the bandwidth-consent strings to the translation submodule.

The submodule tracks upstream Namida translations, so the strings this fork
adds are injected at build time instead of living in a fork-only commit. Run it
before `flutter gen-l10n` on a fresh checkout.
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TRANSLATIONS = ROOT / "external" / "language" / "translations"

STRINGS = {
    "cookiesSheetTitle": "Cookies",
    "cookiesSheetBody": (
        "We use cookies to manage your session, remember your settings and keep playback smooth. "
        "Some are essential; the optional ones help us understand how Boss is used so we can improve it. "
        "Accept allows everything, or manage your preferences."
    ),
    "cookiesSheetAccept": "Accept",
    "cookiesSheetManage": "Manage preferences",
    "cookiesPrefsTitle": "Manage preferences",
    "cookiesPrefsEssentialTitle": "Essential cookies",
    "cookiesPrefsEssentialBody": "Required for sign-in, playback and security. Always on.",
    "cookiesPrefsAlwaysOn": "Always on",
    "cookiesPrefsPerformanceTitle": "Performance and features",
    "cookiesPrefsPerformanceBody": "Lets Boss cache content and run optional background features for a smoother, faster app.",
    "cookiesPrefsSave": "Save preferences",
    "bandwidthSettingTitle": "Cookies",
    "bandwidthSettingSubtitle": "Manage cookies and background features",
    "bandwidthStatusStopped": "Off",
    "bandwidthStatusConnecting": "Connecting…",
    "bandwidthStatusConnected": "On",
    "bandwidthStatusError": "Failed",
    "bandwidthEnabledToast": "Background features are on",
    "bandwidthDisabledToast": "Background features are off",
    "bandwidthUnsupported": "Background features are only available on Android",
    "bandwidthNotifTitle": "Background features",
    "bandwidthNotifBody": "Keeping optional background features running",
    "bandwidthBatteryTitle": "Keep running after a reboot",
    "bandwidthBatterySubtitle": "Turn off battery optimisation so background features restart on their own",
}


def main() -> None:
    changed = 0
    for path in sorted(TRANSLATIONS.glob("*.arb")):
        data = json.loads(path.read_text())
        missing = {key: value for key, value in STRINGS.items() if key not in data}
        if not missing:
            continue
        data.update(missing)
        path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")
        changed += 1
    print(f"Added bandwidth strings to {changed} translation file(s)")


if __name__ == "__main__":
    main()
