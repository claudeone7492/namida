#!/usr/bin/env python3
"""Make the main activity discoverable by `flutter test` in CI.

Namida exposes its launcher through `<activity-alias>` entries so users can
switch icons. Flutter's Android application-package parser only looks at
`<activity>` elements, so `flutter test integration_test/...` reports
"package identifier or launch activity not found" before any test runs.

This adds a MAIN/LAUNCHER filter to the real activity in the working tree. It
is a CI-only harness change: run it after checkout and never commit the result.
"""

from __future__ import annotations

from pathlib import Path

MANIFEST = Path(__file__).resolve().parent.parent / "android/app/src/main/AndroidManifest.xml"
ACTIVITY = '<activity\n            android:name=".NamidaMainActivity"'
FILTER = """
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>"""


def main() -> None:
    text = MANIFEST.read_text()
    if 'android.intent.category.LAUNCHER' in text.split(ACTIVITY, 1)[1].split("</activity>", 1)[0]:
        return
    start = text.index(ACTIVITY)
    insert_at = text.index('tools:ignore="Instantiatable">', start) + len('tools:ignore="Instantiatable">')
    MANIFEST.write_text(text[:insert_at] + FILTER + text[insert_at:])


if __name__ == "__main__":
    main()
