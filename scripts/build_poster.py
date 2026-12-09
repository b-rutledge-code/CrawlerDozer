#!/usr/bin/env python3
"""Composite Road Builder: Dozer Workshop / SELECT MODS poster art.

Matches the DumpTruck Road Builder poster language: square crop of an in-game
iso shot with one diagonal cleared corridor, soft separation, and a single-line
yellow title. Writes 512x512 PNG to:

  Contents/mods/CrawlerDozer/42.20/poster.png
  preview.png

Examples:
  python3 scripts/build_poster.py
  python3 scripts/build_poster.py --source art/poster_source_raw.png \\
      --cx 0.45 --cy 0.48 --crop-size 900
"""
from __future__ import annotations

import argparse
import os
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter, ImageFont, ImageOps

HERE = Path(__file__).resolve().parent
MOD = HERE.parent
DEFAULT_SOURCE = MOD / "art" / "poster_source_raw.png"
POSTER_OUT = MOD / "Contents" / "mods" / "CrawlerDozer" / "42.20" / "poster.png"
PREVIEW_OUT = MOD / "preview.png"

OUT_SIZE = 512
FONT_PATH = "/System/Library/Fonts/Supplemental/Impact.ttf"

# Matched to Road Builder dump-truck poster title yellow (~mode 250,233,87).
TITLE_YELLOW = (250, 233, 87, 255)
OUTLINE = (18, 16, 10, 200)
SHADOW = (0, 0, 0, 120)
TITLE_TEXT = "Road Builder: Dozer"


def load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    try:
        return ImageFont.truetype(FONT_PATH, size=size)
    except OSError:
        return ImageFont.load_default()


def crop_square(im: Image.Image, cx: float, cy: float, crop_size: int) -> Image.Image:
    w, h = im.size
    side = max(64, min(int(crop_size), w, h))
    cx_px = int(cx * w)
    cy_px = int(cy * h)
    left = max(0, min(w - side, cx_px - side // 2))
    top = max(0, min(h - side, cy_px - side // 2))
    return im.crop((left, top, left + side, top + side))


def apply_contrast(im: Image.Image, factor: float) -> Image.Image:
    if abs(factor - 1.0) < 1e-3:
        return im
    return ImageEnhance.Contrast(im).enhance(factor)


def apply_vignette(im: Image.Image, strength: float = 0.55) -> Image.Image:
    """Soft radial dark edge vignette. strength 0..1."""
    w, h = im.size
    strength = max(0.0, min(1.0, strength))
    if strength <= 0:
        return im
    # Build radial alpha mask (white center → black edge).
    mask = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(mask)
    # Ellipse larger than frame so center stays bright.
    pad = int(min(w, h) * 0.08)
    draw.ellipse((-pad, -pad, w + pad, h + pad), fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=int(min(w, h) * 0.28)))
    # Invert: edges darken.
    edge = ImageOps.invert(mask)
    # Scale edge darkness by strength.
    edge = edge.point(lambda p: int(p * strength))
    dark = Image.new("RGB", (w, h), (0, 0, 0))
    base = im.convert("RGB")
    return Image.composite(dark, base, edge)


def apply_bottom_scrim(im: Image.Image, height_frac: float = 0.28, max_alpha: int = 170) -> Image.Image:
    """Dark gradient across the lower portion for title readability."""
    w, h = im.size
    base = im.convert("RGBA")
    scrim = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(scrim)
    band = max(1, int(h * height_frac))
    y0 = h - band
    for i in range(band):
        t = i / (band - 1) if band > 1 else 1.0
        # Ease-in toward bottom.
        a = int(max_alpha * (t ** 1.35))
        draw.line([(0, y0 + i), (w, y0 + i)], fill=(0, 0, 0, a))
    return Image.alpha_composite(base, scrim)


def _text_size(font: ImageFont.ImageFont, text: str) -> tuple[int, int]:
    bbox = font.getbbox(text)
    return bbox[2] - bbox[0], bbox[3] - bbox[1]


def _draw_text_outlined(
    draw: ImageDraw.ImageDraw,
    xy: tuple[int, int],
    text: str,
    font: ImageFont.ImageFont,
    fill: tuple[int, int, int, int],
    outline: tuple[int, int, int, int],
    outline_width: int,
    shadow: tuple[int, int, int, int] | None = None,
    shadow_offset: tuple[int, int] = (3, 3),
) -> None:
    x, y = xy
    if shadow is not None:
        sx, sy = shadow_offset
        draw.text((x + sx, y + sy), text, font=font, fill=shadow)
    if outline_width > 0:
        for dx in range(-outline_width, outline_width + 1):
            for dy in range(-outline_width, outline_width + 1):
                if dx == 0 and dy == 0:
                    continue
                if dx * dx + dy * dy > outline_width * outline_width:
                    continue
                draw.text((x + dx, y + dy), text, font=font, fill=outline)
    draw.text((x, y), text, font=font, fill=fill)


def draw_title_lockup(im: Image.Image) -> Image.Image:
    """Single-line yellow title matching DumpTruck Road Builder poster."""
    base = im.convert("RGBA")
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    w, h = base.size

    margin = int(w * 0.05)
    max_word_w = w - 2 * margin
    size = 54
    font = load_font(size)
    while size > 28:
        tw, _ = _text_size(font, TITLE_TEXT)
        if tw <= max_word_w:
            break
        size -= 1
        font = load_font(size)

    tw, th = _text_size(font, TITLE_TEXT)
    bottom_pad = int(h * 0.06)
    x = (w - tw) // 2
    y = h - bottom_pad - th
    _draw_text_outlined(
        draw,
        (x, y),
        TITLE_TEXT,
        font,
        TITLE_YELLOW,
        OUTLINE,
        outline_width=max(2, size // 20),
        shadow=SHADOW,
        shadow_offset=(2, 2),
    )
    return Image.alpha_composite(base, overlay)


def build(
    source: Path,
    cx: float,
    cy: float,
    crop_size: int,
    contrast: float,
    vignette: float,
    scrim_frac: float,
) -> Image.Image:
    im = Image.open(source).convert("RGBA")
    square = crop_square(im, cx=cx, cy=cy, crop_size=crop_size)
    square = square.resize((OUT_SIZE, OUT_SIZE), Image.Resampling.LANCZOS)
    square = apply_contrast(square, contrast)
    square = apply_vignette(square, strength=vignette)
    square = apply_bottom_scrim(square, height_frac=scrim_frac)
    square = draw_title_lockup(square)
    return square.convert("RGB")


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    p.add_argument("--cx", type=float, default=0.48, help="Crop center X as fraction of width")
    p.add_argument("--cy", type=float, default=0.52, help="Crop center Y as fraction of height")
    p.add_argument("--crop-size", type=int, default=820, help="Square crop side in source pixels")
    p.add_argument("--contrast", type=float, default=1.14)
    p.add_argument("--vignette", type=float, default=0.52)
    p.add_argument("--scrim", type=float, default=0.28, help="Bottom scrim height fraction")
    p.add_argument("--preview-thumbs", action="store_true", help="Also write 256 and 64 thumbs under art/")
    return p.parse_args()


def main() -> None:
    args = parse_args()
    source = args.source
    if not source.is_file():
        raise SystemExit(f"Source not found: {source}")

    out = build(
        source=source,
        cx=args.cx,
        cy=args.cy,
        crop_size=args.crop_size,
        contrast=args.contrast,
        vignette=args.vignette,
        scrim_frac=args.scrim,
    )

    POSTER_OUT.parent.mkdir(parents=True, exist_ok=True)
    out.save(POSTER_OUT, format="PNG", optimize=True)
    out.save(PREVIEW_OUT, format="PNG", optimize=True)
    print(f"Wrote {POSTER_OUT}")
    print(f"Wrote {PREVIEW_OUT}")

    if args.preview_thumbs:
        art = MOD / "art"
        art.mkdir(parents=True, exist_ok=True)
        out.resize((256, 256), Image.Resampling.LANCZOS).save(art / "poster_thumb_256.png")
        out.resize((64, 64), Image.Resampling.LANCZOS).save(art / "poster_thumb_64.png")
        print(f"Wrote {art / 'poster_thumb_256.png'}")
        print(f"Wrote {art / 'poster_thumb_64.png'}")


if __name__ == "__main__":
    main()
