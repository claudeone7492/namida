#!/usr/bin/env python3
"""Sync native display names from lib/core/branding.dart.

Dart constants cannot be read by the Android/iOS/desktop build systems, so the
platform files keep a generated copy of the brand name. Run this after changing
`Branding.appName`:

    python3 scripts/sync_branding.py
"""

from __future__ import annotations

import re
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BRANDING = ROOT / "lib" / "core" / "branding.dart"


def read_app_name() -> str:
    text = BRANDING.read_text()
    match = re.search(r"static const String appName = '([^']+)';", text)
    if not match:
        raise SystemExit("Could not find Branding.appName")
    return match.group(1)


def replace_line_value(path: Path, key: str, value: str) -> None:
    lines = path.read_text().splitlines(keepends=True)
    changed = False
    for index, line in enumerate(lines):
        if line.strip() == key and index + 1 < len(lines):
            lines[index + 1] = re.sub(r"<string>.*</string>", f"<string>{value}</string>", lines[index + 1])
            changed = True
    if changed:
        path.write_text("".join(lines))


def sync_android(app_name: str) -> None:
    manifest = ROOT / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    lines = manifest.read_text().splitlines(keepends=True)
    for index, line in enumerate(lines):
        if 'android:label="' not in line or "@string/" in line:
            continue
        context = "".join(lines[max(0, index - 12) : index])
        label = f"{app_name} Shuffle" if "NamidaShuffleQuickSettingsTile" in context else app_name
        lines[index] = re.sub(r'android:label="[^"]*"', f'android:label="{label}"', line)
    manifest.write_text("".join(lines))

    strings = ROOT / "android" / "app" / "src" / "main" / "res" / "values" / "strings.xml"
    text = strings.read_text()
    text = re.sub(r'<string name="app_name">.*</string>', f'<string name="app_name">{app_name}</string>', text)
    text = re.sub(r'<string name="widget_label">.*</string>', f'<string name="widget_label">{app_name}</string>', text)
    strings.write_text(text)


def sync_ios(app_name: str) -> None:
    plist = ROOT / "ios" / "Runner" / "Info.plist"
    replace_line_value(plist, "<key>CFBundleDisplayName</key>", app_name)
    replace_line_value(plist, "<key>CFBundleName</key>", app_name)

    for extension in ("NamidaWidgets", "NamidaShare"):
        extension_plist = ROOT / "ios" / extension / "Info.plist"
        if extension_plist.exists():
            replace_line_value(extension_plist, "<key>CFBundleDisplayName</key>", app_name)


def sync_macos(app_name: str) -> None:
    config = ROOT / "macos" / "Runner" / "Configs" / "AppInfo.xcconfig"
    text = config.read_text()
    text = re.sub(r"^PRODUCT_NAME = .*$", f"PRODUCT_NAME = {app_name}", text, flags=re.MULTILINE)
    config.write_text(text)

    text = config.read_text()
    text = re.sub(
        r"^PRODUCT_COPYRIGHT = .*$",
        f"PRODUCT_COPYRIGHT = Copyright © {datetime.now().year} {app_name}",
        text,
        flags=re.MULTILINE,
    )
    config.write_text(text)

    plist = ROOT / "macos" / "Runner" / "Info.plist"
    replace_line_value(plist, "<key>CFBundleDisplayName</key>", app_name)


def sync_windows(app_name: str) -> None:
    main = ROOT / "windows" / "runner" / "main.cpp"
    text = main.read_text()
    text = re.sub(r'window\.Create\(L"[^"]*"', f'window.Create(L"{app_name}"', text)
    main.write_text(text)

    rc = ROOT / "windows" / "runner" / "Runner.rc"
    text = rc.read_text()
    text = re.sub(r'VALUE "FileDescription", "[^"]*"', f'VALUE "FileDescription", "{app_name}"', text)
    text = re.sub(r'VALUE "ProductName", "[^"]*"', f'VALUE "ProductName", "{app_name}"', text)
    text = re.sub(r'VALUE "CompanyName", "[^"]*"', f'VALUE "CompanyName", "{app_name}"', text)
    text = re.sub(
        r'VALUE "LegalCopyright", "[^"]*"',
        f'VALUE "LegalCopyright", "Copyright (C) {datetime.now().year} {app_name}. All rights reserved."',
        text,
    )
    rc.write_text(text)


def sync_pubspec(app_name: str) -> None:
    pubspec = ROOT / "pubspec.yaml"
    text = pubspec.read_text()
    text = re.sub(r"^  display_name: .*$", f"  display_name: {app_name}", text, flags=re.MULTILINE)
    text = re.sub(r"^  publisher_display_name: .*$", f"  publisher_display_name: {app_name}", text, flags=re.MULTILINE)
    text = re.sub(r"^  name: .*$", f"  name: {app_name}", text, flags=re.MULTILINE)
    text = re.sub(r"^  publisher: .*$", f"  publisher: {app_name}", text, flags=re.MULTILINE)
    pubspec.write_text(text)


def sync_linux(app_name: str) -> None:
    source = ROOT / "linux" / "runner" / "my_application.cc"
    text = source.read_text()
    text = re.sub(r'gtk_header_bar_set_title\(header_bar, "[^"]*"\);', f'gtk_header_bar_set_title(header_bar, "{app_name}");', text)
    text = re.sub(r'gtk_window_set_title\(window, "[^"]*"\);', f'gtk_window_set_title(window, "{app_name}");', text)
    source.write_text(text)

    desktop = ROOT / "linux" / "com.msob7y.namida.desktop"
    desktop_text = desktop.read_text()
    desktop_text = re.sub(r"^Name=.*$", f"Name={app_name}", desktop_text, flags=re.MULTILINE)
    desktop.write_text(desktop_text)


def main() -> None:
    app_name = read_app_name()
    sync_android(app_name)
    sync_ios(app_name)
    sync_macos(app_name)
    sync_windows(app_name)
    sync_linux(app_name)
    sync_pubspec(app_name)
    print(f"Synced native display names to {app_name!r}")


if __name__ == "__main__":
    main()
