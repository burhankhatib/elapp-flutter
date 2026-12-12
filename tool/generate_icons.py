#!/usr/bin/env python3
"""Generates all iOS AppIcon.appiconset and Android adaptive/legacy launcher icons from EL App assets."""

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
APP_ICON_SRC = ROOT / "assets" / "icons" / "app-icon.png"
ANDROID_FG_SRC = ROOT / "assets" / "icons" / "android-icon-foreground.png"
ANDROID_BG_SRC = ROOT / "assets" / "icons" / "android-icon-background.png"
ANDROID_MONO_SRC = ROOT / "assets" / "icons" / "android-icon-monochrome.png"
SPLASH_SRC = ROOT / "assets" / "icons" / "splash-icon.png"

BG_COLOR = (250, 250, 250)  # #FAFAFA paper


def flatten_opaque(img: Image.Image) -> Image.Image:
    rgba = img.convert("RGBA")
    bg = Image.new("RGBA", rgba.size, (*BG_COLOR, 255))
    return Image.alpha_composite(bg, rgba).convert("RGB")


def generate_ios_icons() -> None:
    ios_dir = ROOT / "ios" / "Runner" / "Assets.xcassets" / "AppIcon.appiconset"
    src = flatten_opaque(Image.open(APP_ICON_SRC))

    ios_targets = {
        "Icon-App-20x20@1x.png": 20,
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@1x.png": 29,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@1x.png": 40,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-76x76@1x.png": 76,
        "Icon-App-76x76@2x.png": 152,
        "Icon-App-83.5x83.5@2x.png": 167,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    for filename, px in ios_targets.items():
        resized = src.resize((px, px), Image.Resampling.LANCZOS)
        resized.save(ios_dir / filename, format="PNG")

    launch_dir = ROOT / "ios" / "Runner" / "Assets.xcassets" / "LaunchImage.imageset"
    splash = Image.open(SPLASH_SRC).convert("RGBA")
    for filename, px in [
        ("LaunchImage.png", 128),
        ("LaunchImage@2x.png", 256),
        ("LaunchImage@3x.png", 384),
    ]:
        splash.resize((px, px), Image.Resampling.LANCZOS).save(
            launch_dir / filename, format="PNG"
        )


def generate_android_icons() -> None:
    res_dir = ROOT / "android" / "app" / "src" / "main" / "res"
    legacy_src = Image.open(APP_ICON_SRC).convert("RGBA")
    fg_src = Image.open(ANDROID_FG_SRC).convert("RGBA")
    bg_src = flatten_opaque(Image.open(ANDROID_BG_SRC))
    mono_src = Image.open(ANDROID_MONO_SRC).convert("RGBA")

    densities = {
        "mipmap-mdpi": (48, 108),
        "mipmap-hdpi": (72, 162),
        "mipmap-xhdpi": (96, 216),
        "mipmap-xxhdpi": (144, 324),
        "mipmap-xxxhdpi": (192, 432),
    }

    for folder, (legacy_px, adaptive_px) in densities.items():
        target = res_dir / folder
        target.mkdir(parents=True, exist_ok=True)
        legacy_src.resize((legacy_px, legacy_px), Image.Resampling.LANCZOS).save(
            target / "ic_launcher.png", format="PNG"
        )
        fg_src.resize((adaptive_px, adaptive_px), Image.Resampling.LANCZOS).save(
            target / "ic_launcher_foreground.png", format="PNG"
        )
        bg_src.resize((adaptive_px, adaptive_px), Image.Resampling.LANCZOS).save(
            target / "ic_launcher_background.png", format="PNG"
        )
        mono_src.resize((adaptive_px, adaptive_px), Image.Resampling.LANCZOS).save(
            target / "ic_launcher_monochrome.png", format="PNG"
        )

    anydpi = res_dir / "mipmap-anydpi-v26"
    anydpi.mkdir(parents=True, exist_ok=True)
    adaptive_xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
"""
    (anydpi / "ic_launcher.xml").write_text(adaptive_xml, encoding="utf-8")


if __name__ == "__main__":
    generate_ios_icons()
    generate_android_icons()
    print("Generated all iOS and Android EL App icons successfully.")
