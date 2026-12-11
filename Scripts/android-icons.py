"""Makes the Android launcher and notification icons of LIGOWSKY from the iOS app icon (phase A8, build item 7).

    python Scripts/android-icons.py            writes the icons and ligowsky_flutter/app/android/icon-source.json
    python Scripts/android-icons.py --preview <folder>   also writes preview PNGs (not shipped)

Needs Python 3 with Pillow on the machine that runs it (a build-time tool, like ffmpeg for the detector fixtures);
nothing is added to the app, to pub.dev or to Gradle. The outputs are committed, so a build never runs this.

Source: LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png (RGB, white background). Its SHA-256 is
written to icon-source.json and checked by app/test/gate_test.dart, so a changed source shows up as a failing test
until this script is run again.

What it makes (res = ligowsky_flutter/app/android/app/src/main/res):
  * adaptive icon (Android 8+, every phone the app runs on: minSdk 26): mipmap-anydpi-v26/ic_launcher.xml with
      background  @color/ic_launcher_background, the source's white;
      foreground  mipmap-*/ic_launcher_foreground.png, the logo with the white taken out (exact over white), inside
                  the 66 dp safe circle of the 108 dp layer;
      monochrome  mipmap-*/ic_launcher_monochrome.png, the logo's shape in white for Android 13 themed icons;
  * legacy mipmap-*/ic_launcher.png (48 dp), the logo on white, for tools that read the PNG;
  * the notification small icon: drawable-*/ligowsky_stat_reminder.png in packages/trap_platform (24 dp, white
    shape on transparent, as Android draws status-bar icons): the whole logo's silhouette, the same shape as the
    themed icon. (A crop of the clay and crosshair alone was tried and dropped: at 24 dp it took in pieces of the
    streaks and of the ribbon under the clay.)

After this script, on a Mac, run `swift Tools/brand/make_launch_icon_dark.swift`: it makes
mipmap-*/ic_launcher_foreground_dark.png (the foreground with a light crosshair, for the dark launch screen of
ADR-029) from the foregrounds written here. app/test/gate_test.dart checks that both exist at every density.
"""

import hashlib
import json
import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "LIGOWSKY", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
APP_RES = os.path.join(ROOT, "ligowsky_flutter", "app", "android", "app", "src", "main", "res")
PLATFORM_RES = os.path.join(ROOT, "ligowsky_flutter", "packages", "trap_platform", "android", "src", "main", "res")
RECORD = os.path.join(ROOT, "ligowsky_flutter", "app", "android", "icon-source.json")

DENSITIES = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}
LOGO_WIDTH_OF_LAYER = 0.56  # a 2.7:1 logo whose corners stay inside the 66/108 safe circle
LEGACY_LOGO_WIDTH = 0.86


def unwhite(img):
    """RGBA whose composite over white is the RGB input: alpha = how far the pixel is from white."""
    src = img.convert("RGB")
    out = Image.new("RGBA", src.size)
    px, po = src.load(), out.load()
    for y in range(src.height):
        for x in range(src.width):
            r, g, b = px[x, y]
            a = 255 - min(r, g, b)
            if a <= 6:  # paper white and JPEG-like noise around it
                po[x, y] = (0, 0, 0, 0)
                continue
            k = 255.0 / a
            po[x, y] = tuple(max(0, min(255, round(255 - (255 - c) * k))) for c in (r, g, b)) + (a,)
    return out


def shape(rgba, boost):
    """White with the input's alpha raised by [boost]: the one-colour silhouette Android tints."""
    alpha = rgba.getchannel("A").point(lambda a: min(255, int(a * boost)))
    out = Image.new("RGBA", rgba.size, (255, 255, 255, 0))
    out.putalpha(alpha)
    return out


def on_canvas(logo, size, width_fraction, background=None):
    canvas = Image.new("RGBA", (size, size), background or (0, 0, 0, 0))
    w = round(size * width_fraction)
    h = round(logo.height * w / logo.width)
    scaled = logo.resize((w, h), Image.LANCZOS)
    canvas.alpha_composite(scaled, ((size - w) // 2, (size - h) // 2))
    return canvas


def save(img, folder, name):
    os.makedirs(folder, exist_ok=True)
    path = os.path.join(folder, name)
    img.save(path, optimize=True)
    return path


def main():
    preview = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else None
    data = open(SOURCE, "rb").read()
    digest = hashlib.sha256(data).hexdigest()
    source = Image.open(SOURCE)
    assert source.size == (1024, 1024), source.size
    background = source.convert("RGB").getpixel((0, 0))

    clear = unwhite(source)
    logo = clear.crop(clear.getbbox())
    mono = shape(logo, 2.2)
    stat = shape(logo, 2.6)

    written = []
    for name, scale in DENSITIES.items():
        layer = round(108 * scale)
        written.append(save(on_canvas(logo, layer, LOGO_WIDTH_OF_LAYER), os.path.join(APP_RES, f"mipmap-{name}"),
                            "ic_launcher_foreground.png"))
        written.append(save(on_canvas(mono, layer, LOGO_WIDTH_OF_LAYER), os.path.join(APP_RES, f"mipmap-{name}"),
                            "ic_launcher_monochrome.png"))
        legacy = on_canvas(logo, round(48 * scale), LEGACY_LOGO_WIDTH, background + (255,))
        written.append(save(legacy, os.path.join(APP_RES, f"mipmap-{name}"), "ic_launcher.png"))
        icon = round(24 * scale)
        stat_icon = Image.new("RGBA", (icon, icon), (255, 255, 255, 0))
        side = round(icon * 22 / 24)  # 1 dp margin, as the Material status-bar grid
        scaled = stat.resize((side, round(stat.height * side / stat.width)), Image.LANCZOS)
        stat_icon.alpha_composite(scaled, ((icon - scaled.width) // 2, (icon - scaled.height) // 2))
        written.append(save(stat_icon, os.path.join(PLATFORM_RES, f"drawable-{name}"), "ligowsky_stat_reminder.png"))

    anydpi = os.path.join(APP_RES, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    with open(os.path.join(anydpi, "ic_launcher.xml"), "w", encoding="utf-8", newline="\n") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                "<!-- The LIGOWSKY launcher icon (phase A8), made by Scripts/android-icons.py from the iOS AppIcon-1024.png.\n"
                "     monochrome is the shape Android 13+ tints for themed icons. -->\n"
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@color/ic_launcher_background" />\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
                '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
                "</adaptive-icon>\n")
    values = os.path.join(APP_RES, "values")
    with open(os.path.join(values, "ic_launcher_background.xml"), "w", encoding="utf-8", newline="\n") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                "<!-- The adaptive icon's background layer: the white of AppIcon-1024.png (Scripts/android-icons.py). -->\n"
                "<resources>\n"
                f'    <color name="ic_launcher_background">#{background[0]:02X}{background[1]:02X}{background[2]:02X}</color>\n'
                "</resources>\n")

    with open(RECORD, "w", encoding="utf-8", newline="\n") as f:
        json.dump({
            "source": "LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png",
            "sha256": digest,
            "generator": "Scripts/android-icons.py",
            "background": f"#{background[0]:02X}{background[1]:02X}{background[2]:02X}",
            "logoWidthOfLayer": LOGO_WIDTH_OF_LAYER,
            "notificationIcon": "the whole logo's silhouette",
        }, f, indent=2)
        f.write("\n")

    print(f"source {SOURCE}\nsha256 {digest}\nbackground #{background[0]:02X}{background[1]:02X}{background[2]:02X}")
    for p in written:
        print(os.path.relpath(p, ROOT).replace(os.sep, "/"), Image.open(p).size)

    if preview:
        os.makedirs(preview, exist_ok=True)
        big = 432
        fg = on_canvas(logo, big, LOGO_WIDTH_OF_LAYER)
        full = Image.new("RGBA", (big, big), background + (255,))
        full.alpha_composite(fg)
        # The launcher's circle mask (the strictest common shape) and the 66 dp safe circle.
        mask = Image.new("L", (big, big), 0)
        from PIL import ImageDraw
        ImageDraw.Draw(mask).ellipse((big * 9 / 108, big * 9 / 108, big * 99 / 108, big * 99 / 108), fill=255)
        circle = Image.new("RGBA", (big, big), (40, 40, 40, 255))
        circle.paste(full, (0, 0), mask)
        guide = circle.copy()
        ImageDraw.Draw(guide).ellipse((big * 21 / 108, big * 21 / 108, big * 87 / 108, big * 87 / 108),
                                      outline=(255, 0, 0, 255), width=2)
        guide.save(os.path.join(preview, "adaptive-circle-with-safe-zone.png"))
        themed = Image.new("RGBA", (big, big), (40, 40, 40, 255))
        disc = Image.new("RGBA", (big, big), (60, 70, 90, 255))
        themed.paste(disc, (0, 0), mask)
        tint = on_canvas(mono, big, LOGO_WIDTH_OF_LAYER)
        tinted = Image.new("RGBA", (big, big), (200, 220, 255, 0))
        tinted.putalpha(tint.getchannel("A"))
        themed.alpha_composite(tinted)
        themed.save(os.path.join(preview, "themed-monochrome.png"))
        for name in ("mdpi", "xxxhdpi"):
            p = os.path.join(PLATFORM_RES, f"drawable-{name}", "ligowsky_stat_reminder.png")
            s = Image.open(p)
            dark = Image.new("RGBA", s.size, (30, 30, 30, 255))
            dark.alpha_composite(s)
            dark.resize((s.width * 8, s.height * 8), Image.NEAREST).save(os.path.join(preview, f"stat-{name}-x8.png"))


if __name__ == "__main__":
    main()
