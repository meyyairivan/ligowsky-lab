"""Makes the LIGOWSKY logo files from the logo with the old wordmark (rename, phase 5, 29 Nov 2026).

    python Tools/brand/make_wordmark.py <source logo.jpeg> <out folder>

Keeps the emblem (infinity ribbon, clay, reticle) and the tagline of the source exactly, clears the wordmark band and
draws "LIGOWSKY" there: Bahnschrift Bold (Windows), stretched to the old wordmark's width, slanted like it, "LIGO" in
the blue gradient and "WSKY" in the orange gradient sampled from the old letters.

Writes into <out folder>:
  logo.jpeg                  1600 x 800, white ground (the source of everything below)
  ligowsky-logo.png          1600 x 800, transparent, for a light ground   (Tools/brand/make_transparent.swift, light)
  ligowsky-logo-dark.png     1600 x 800, transparent, grey parts lightened (make_transparent.swift --dark)
  ligowsky-logo-480.png      480 x 240 of ligowsky-logo.png, for the PDF and PNG reports (trap_reports, TrapReports)

Needs Python 3 with Pillow and the Bahnschrift font (C:/Windows/Fonts/bahnschrift.ttf). A build-time tool only.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

FONT = "C:/Windows/Fonts/bahnschrift.ttf"
BAND = (486, 648)            # rows of the old wordmark (ink 491..642), cleared to white
BOX = (72, 491, 1528, 642)   # where the new word goes: left, top, right, bottom (the old word's ink box)
SLANT = 0.27                 # horizontal shift per unit of height (about 15 degrees, as the old letters)
SS = 3                       # supersampling
BLUE = [(0.0, (8, 178, 200)), (0.45, (6, 92, 122)), (1.0, (3, 46, 74))]
ORANGE = [(0.0, (250, 156, 8)), (0.45, (254, 88, 2)), (1.0, (214, 58, 0))]


def ramp(stops, t):
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t <= t1:
            k = (t - t0) / (t1 - t0) if t1 > t0 else 0
            return tuple(round(a + (b - a) * k) for a, b in zip(c0, c1))
    return stops[-1][1]


def gradient(size, stops):
    w, h = size
    col = Image.new("RGB", (1, h))
    for y in range(h):
        col.putpixel((0, y), ramp(stops, y / max(1, h - 1)))
    return col.resize((w, h))


def word_mask(text, cap_px):
    """White-on-black mask of `text`, its caps exactly cap_px high, cropped to the ink."""
    size = cap_px
    font = ImageFont.truetype(FONT, size)
    font.set_variation_by_name("Bold")
    top, bottom = font.getbbox("H")[1], font.getbbox("H")[3]
    size = round(size * cap_px / (bottom - top))
    font = ImageFont.truetype(FONT, size)
    font.set_variation_by_name("Bold")
    l, t, r, b = font.getbbox(text)
    img = Image.new("L", (r - l + 4, b - t + 4), 0)
    ImageDraw.Draw(img).text((2 - l, 2 - t), text, font=font, fill=255)
    return img.crop(img.getbbox()), font, l


def build_wordmark(width, height):
    """RGBA image of the slanted two-colour word, exactly width x height (at SS x)."""
    W, H = width * SS, height * SS
    mask, font, _ = word_mask("LIGOWSKY", H)
    split = font.getlength("LIGO") / font.getlength("LIGOWSKY")
    slant_px = round(SLANT * H)
    mask = mask.resize((W - slant_px, H), Image.LANCZOS)          # stretch to the old word's width
    sheared = mask.transform((W, H), Image.AFFINE, (1, SLANT, -slant_px, 0, 1, 0), Image.BICUBIC)
    split_x = round(split * (W - slant_px))
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    blue, orange = gradient((W, H), BLUE), gradient((W, H), ORANGE)
    for x0, x1, fill in ((0, split_x, blue), (split_x, W, orange)):
        part = Image.new("L", (W, H), 0)
        # the split follows the slant, so the colour change sits in the gap between O and W
        poly = [(x0 + (slant_px if x0 else 0), 0), (x1 + (slant_px if x1 < W else 0), 0), (x1, H), (x0, H)]
        ImageDraw.Draw(part).polygon(poly, fill=255)
        alpha = Image.composite(sheared, Image.new("L", (W, H), 0), part)
        out.paste(fill, (0, 0), alpha)
    return out.resize((width, height), Image.LANCZOS)


def to_transparent(img, dark):
    """Port of Tools/brand/make_transparent.swift: colour to alpha against white, straight alpha out."""
    img = img.convert("RGB")
    w, h = img.size
    src = img.load()
    out = Image.new("RGBA", (w, h))
    dst = out.load()
    noise = 12.0
    for y in range(h):
        in_tag = 645 * h / 800 <= y <= 715 * h / 800
        for x in range(w):
            c = src[x, y]
            alpha = max(0.0, min(1.0, ((255 - min(c)) - noise) / (255 - noise)))
            if alpha <= 0:
                dst[x, y] = (0, 0, 0, 0)
                continue
            s = [max(0.0, min(255.0, (v - 255 * (1 - alpha)) / alpha)) for v in c]
            in_ret = 960 * w / 1600 <= x <= 1390 * w / 1600 and 40 * h / 800 <= y <= 425 * h / 800
            if dark and (in_ret or in_tag) and max(s) - min(s) < 40:
                v = max(170.0, 255 - sum(s) / 3)
                s = [v, v, v]
            dst[x, y] = (round(s[0]), round(s[1]), round(s[2]), round(alpha * 255))
    return out


def main():
    src, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    logo = Image.open(src).convert("RGB")
    ImageDraw.Draw(logo).rectangle((0, BAND[0], logo.width, BAND[1]), fill=(255, 255, 255))
    l, t, r, b = BOX
    word = build_wordmark(r - l, b - t)
    logo.paste(word, (l, t), word)
    logo.save(os.path.join(out_dir, "logo.jpeg"), quality=95)
    light = to_transparent(logo, dark=False)
    light.save(os.path.join(out_dir, "ligowsky-logo.png"))
    to_transparent(logo, dark=True).save(os.path.join(out_dir, "ligowsky-logo-dark.png"))
    light.resize((480, 240), Image.LANCZOS).save(os.path.join(out_dir, "ligowsky-logo-480.png"))
    print("wrote logo.jpeg, ligowsky-logo.png, ligowsky-logo-dark.png, ligowsky-logo-480.png in", out_dir)


if __name__ == "__main__":
    main()
