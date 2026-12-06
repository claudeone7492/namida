#!/usr/bin/env python3
"""Replace the legacy brand name in the translation submodule.

`Branding.appName` is the source of truth for the UI name. The ARB files live
in the `external/language` submodule, so a fresh checkout still contains the
upstream name. Run this once after `git submodule update --init`:

    python3 scripts/rebrand_translations.py
"""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BRANDING = ROOT / "lib" / "core" / "branding.dart"
TRANSLATIONS = ROOT / "external" / "language" / "translations"


def _read_const(name: str) -> str:
    text = BRANDING.read_text()
    match = re.search(rf"static const String {name} = '([^']+)';", text)
    if not match:
        raise SystemExit(f"Could not find Branding.{name}")
    return match.group(1)


def main() -> None:
    app_name = _read_const("appName")
    legacy_name = _read_const("legacyAppName")
    # ASCII-only boundaries keep identifiers such as
    # `otherDeviceDidNotAnswerItsFirewallMightBeBlockingNamida` intact while
    # still matching translated text like `Namida内`.
    pattern = re.compile(
        rf"(?<![A-Za-z0-9_]){re.escape(legacy_name)}(?![A-Za-z0-9_])",
        re.IGNORECASE,
    )

    targets = list(TRANSLATIONS.rglob("*.arb"))
    generated = ROOT / "lib" / "core" / "translations" / "arb"
    targets.extend(sorted(generated.glob("*.dart")))

    changed = 0
    for path in targets:
        text = path.read_text()
        updated = pattern.sub(app_name, text)
        if updated != text:
            path.write_text(updated)
            changed += 1
            print(f"rebranded {path.relative_to(ROOT)}")

    print(f"Rebranded {changed} translation file(s) to {app_name!r}")


if __name__ == "__main__":
    main()
