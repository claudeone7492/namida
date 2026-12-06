#!/usr/bin/env python3
"""Generate platform icons, splash art and in-app logo assets from assets/logos/logo.png.

Run after uploading the logo:

    python3 scripts/sync_logo_icons.py

The script keeps the wordmark asset as-is and derives square/adaptive icons,
the Android 12 splash image and the MSIX logo from it.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

try:
    from PIL import Image
except ImportError:  # pragma: no cover - dependency check
    sys.exit("Pillow is required: python3 -m pip install Pillow")

ROOT = Path(__file__).resolve().parents[1]
LOGO_PATH = ROOT / "assets" / "logos" / "logo.png"
SQUARE_PATH = ROOT / "assets" / "logos" / "logo_square.png"
SPLASH_PATH = ROOT / "assets" / "logos" / "logo_splash.png"

ANDROID_DENSITIES = {
    "mdpi": 108,
    "hdpi": 162,
    "xhdpi": 216,
    "xxhdpi": 324,
    "xxxhdpi": 432,
}
MACOS_SIZES = (16, 32, 64, 128, 256, 512, 1024)
LINUX_SIZES = (128, 256, 512)


def app_name() -> str:
    text = (ROOT / "lib" / "core" / "branding.dart").read_text()
    match = re.search(r"static const String appName = '([^']+)';", text)
    return match.group(1) if match else "Boss"


def load_logo() -> Image.Image:
    if not LOGO_PATH.exists():
        sys.exit(f"Missing logo: {LOGO_PATH}. Upload it first.")
    image = Image.open(LOGO_PATH).convert("RGBA")
    if image.width < 8 or image.height < 8:
        sys.exit(f"Logo is too small: {image.size}")
    return image


def average_luminance(image: Image.Image) -> float:
    pixels = [p for p in image.getdata() if p[3] > 16]
    if not pixels:
        return 255.0
    return sum(0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b, _ in pixels) / len(pixels)


def contain(image: Image.Image, size: int, padding: float) -> Image.Image:
    inner = max(1, int(size * (1.0 - 2.0 * padding)))
    scale = min(inner / image.width, inner / image.height)
    width = max(1, int(image.width * scale))
    height = max(1, int(image.height * scale))
    resized = image.resize((width, height), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(resized, ((size - width) // 2, (size - height) // 2))
    return canvas


def on_background(logo: Image.Image, size: int, background: tuple[int, int, int, int], padding: float = 0.18) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), background)
    canvas.alpha_composite(contain(logo, size, padding))
    return canvas


def monochrome(logo: Image.Image, size: int, padding: float = 0.2) -> Image.Image:
    foreground = contain(logo, size, padding)
    alpha = foreground.getchannel("A")
    white = Image.new("RGBA", (size, size), (255, 255, 255, 255))
    white.putalpha(alpha)
    return white


def save(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, optimize=True)


def main() -> None:
    logo = load_logo()
    light_logo = average_luminance(logo) > 150
    icon_background = (11, 11, 15, 255) if light_logo else (255, 245, 235, 255)

    # In-app brand icon and default layer icon. Keep them transparent: both are
    # tinted at draw time by the theme.
    save(contain(logo, 512, 0.08), ROOT / "assets" / "namida_icon.png")
    save(contain(logo, 564, 0.08), ROOT / "assets" / "namida.png")
    save(monochrome(logo, 1500, 0.24), ROOT / "assets" / "namida_icon_monet.png")

    # Square artwork for MSIX and the Android 12 splash safe zone.
    save(contain(logo, 1024, 0.08), SQUARE_PATH)
    save(contain(logo, 1152, 0.167), SPLASH_PATH)

    # Android adaptive icons (API 26+).
    for density, size in ANDROID_DENSITIES.items():
        folder = ROOT / "android" / "app" / "src" / "main" / "res" / f"mipmap-{density}"
        save(Image.new("RGBA", (size, size), icon_background), folder / "ic_launcher_background.png")
        save(contain(logo, size, 0.2), folder / "ic_launcher_foreground.png")
        save(monochrome(logo, size, 0.2), folder / "ic_launcher_monochrome.png")

    # iOS uses a single 1024px icon.
    save(on_background(logo, 1024, icon_background), ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset" / "icon.png")

    # macOS app icon set.
    for size in MACOS_SIZES:
        save(
            on_background(logo, size, icon_background),
            ROOT / "macos" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset" / f"app_icon_{size}.png",
        )

    # Windows ICO.
    ico_source = on_background(logo, 256, icon_background)
    ico_path = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
    ico_path.parent.mkdir(parents=True, exist_ok=True)
    ico_source.save(ico_path, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

    # Linux icon set (file names stay stable so CMake/desktop entries keep working).
    for size in LINUX_SIZES:
        save(on_background(logo, size, icon_background), ROOT / "linux" / "icons" / f"namida_{size}.png")

    # Point installer/splash metadata at the generated square artwork.
    pubspec = ROOT / "pubspec.yaml"
    text = pubspec.read_text()
    text = re.sub(r"^  logo_path: .*$", "  logo_path: assets/logos/logo_square.png", text, flags=re.MULTILINE)
    lines = text.splitlines()
    splash_images = 0
    for index, line in enumerate(lines):
        if line.strip() == "image: assets/logos/logo.png":
            splash_images += 1
            if splash_images == 2:
                lines[index] = line.replace("assets/logos/logo.png", "assets/logos/logo_splash.png")
    pubspec.write_text("\n".join(lines) + "\n")

    print(f"Generated {app_name()} icons from {LOGO_PATH.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
