"""Makes the web demo's icons of LIGOWSKY from the iOS app icon, in place of Flutter's template icons.

    python Scripts/web-icons.py

Needs Python 3 with Pillow on the machine that runs it (a build-time tool, like Scripts/android-icons.py); nothing is
added to the app or to pub.dev. The outputs are kept in the repository, so a build never runs this.

Source: LIGOWSKY/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png (the logo on white), the same file the Android
icons follow. What it writes (web = ligowsky_flutter/app/web):
  * icons/Icon-192.png, icons/Icon-512.png: the icon as it is, scaled;
  * icons/Icon-maskable-192.png, icons/Icon-maskable-512.png: the icon at 80 % on white, so a round or squircle mask
    cuts only white (the maskable safe zone is the middle 80 %);
  * favicon.png: 32 px.
"""

import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCE = os.path.join(ROOT, "LIGOWSKY", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
WEB = os.path.join(ROOT, "ligowsky_flutter", "app", "web")
MASKABLE_SAFE = 0.8


def plain(src, size):
    return src.resize((size, size), Image.LANCZOS)


def maskable(src, size):
    canvas = Image.new("RGB", (size, size), (255, 255, 255))
    inner = round(size * MASKABLE_SAFE)
    canvas.paste(src.resize((inner, inner), Image.LANCZOS), ((size - inner) // 2, (size - inner) // 2))
    return canvas


def main():
    src = Image.open(SOURCE).convert("RGB")
    outputs = {
        os.path.join("icons", "Icon-192.png"): plain(src, 192),
        os.path.join("icons", "Icon-512.png"): plain(src, 512),
        os.path.join("icons", "Icon-maskable-192.png"): maskable(src, 192),
        os.path.join("icons", "Icon-maskable-512.png"): maskable(src, 512),
        "favicon.png": plain(src, 32),
    }
    for name, img in outputs.items():
        path = os.path.join(WEB, name)
        img.save(path, optimize=True)
        print(f"{name}: {img.width} x {img.height}")


if __name__ == "__main__":
    main()
