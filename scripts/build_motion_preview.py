#!/usr/bin/env python3
"""Square Workshop motion preview: titled spinning-tracks GIF.

Reuses Road Builder: Dozer poster lockup (Impact yellow title, scrim, vignette)
on a sequence of in-game frames. First frame must still read as a static tile.

Examples:
  python3 scripts/build_motion_preview.py \\
      --frames /tmp/cd-gifs/tracks_spin/frame_%04d.png --frame-count 40
  python3 scripts/build_motion_preview.py --promote   # copy candidate → preview.gif
"""
from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
MOD = HERE.parent
sys.path.insert(0, str(HERE))
from build_poster import (  # noqa: E402
    TITLE_TEXT,
    apply_bottom_scrim,
    apply_contrast,
    apply_vignette,
    crop_square,
    draw_title_lockup,
)

OUT_SIZE = 512
ART = MOD / "art"
CANDIDATE = ART / "preview_motion_candidate.gif"
CANDIDATE_STILL = ART / "preview_motion_candidate_still.png"
PREVIEW_GIF = MOD / "preview.gif"
PREVIEW_PNG = MOD / "preview.png"
TITLEBAR = 76  # macOS PZ window chrome in CG grabs


def load_frame(path: Path) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    if im.height > TITLEBAR + 64:
        im = im.crop((0, TITLEBAR, im.width, im.height))
    return im


def stylize(
    im: Image.Image,
    cx: float,
    cy: float,
    crop_size: int,
    contrast: float,
    vignette: float,
    scrim: float,
) -> Image.Image:
    square = crop_square(im, cx=cx, cy=cy, crop_size=crop_size)
    square = square.resize((OUT_SIZE, OUT_SIZE), Image.Resampling.LANCZOS)
    square = apply_contrast(square, contrast)
    square = apply_vignette(square, strength=vignette)
    square = apply_bottom_scrim(square, height_frac=scrim)
    square = draw_title_lockup(square)
    return square.convert("RGB")


def encode_gif(frames_dir: Path, out: Path, fps: int = 5, colors: int = 48) -> None:
    pal = frames_dir / "_palette.png"
    pattern = str(frames_dir / "f_%04d.png")
    vf = f"fps={fps},palettegen=stats_mode=diff:max_colors={colors}"
    subprocess.run(
        [
            "ffmpeg", "-y", "-framerate", str(fps), "-i", pattern,
            "-vf", vf, "-update", "1", str(pal),
        ],
        check=True,
        capture_output=True,
    )
    subprocess.run(
        [
            "ffmpeg", "-y", "-framerate", str(fps), "-i", pattern, "-i", str(pal),
            "-filter_complex",
            f"[0:v]fps={fps}[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle",
            str(out),
        ],
        check=True,
        capture_output=True,
    )


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--frames",
        type=str,
        default="/tmp/cd-gifs/tracks_spin/frame_%04d.png",
        help="printf-style path to source frames",
    )
    p.add_argument("--frame-count", type=int, default=40)
    p.add_argument("--start", type=int, default=0)
    p.add_argument("--cx", type=float, default=0.52)
    p.add_argument("--cy", type=float, default=0.58)
    p.add_argument("--crop-size", type=int, default=780)
    p.add_argument("--contrast", type=float, default=1.14)
    p.add_argument("--vignette", type=float, default=0.52)
    p.add_argument("--scrim", type=float, default=0.28)
    p.add_argument("--fps", type=int, default=5)
    p.add_argument(
        "--promote",
        action="store_true",
        help="Copy approved candidate to preview.gif + still preview.png / poster still",
    )
    return p.parse_args()


def promote() -> None:
    if not CANDIDATE.is_file() or not CANDIDATE_STILL.is_file():
        raise SystemExit(f"Missing candidate — build first ({CANDIDATE.name})")
    import shutil

    shutil.copy2(CANDIDATE, PREVIEW_GIF)
    shutil.copy2(CANDIDATE_STILL, PREVIEW_PNG)
    poster = MOD / "Contents" / "mods" / "CrawlerDozer" / "42.20" / "poster.png"
    poster.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(CANDIDATE_STILL, poster)
    print(f"Wrote {PREVIEW_GIF}")
    print(f"Wrote {PREVIEW_PNG} (still thumb / first-frame twin)")
    print(f"Wrote {poster}")


def main() -> None:
    args = parse_args()
    if args.promote:
        promote()
        return

    work = Path("/tmp/cd-gifs/tracks_spin_poster")
    work.mkdir(parents=True, exist_ok=True)
    for p in work.glob("f_*.png"):
        p.unlink()

    written = 0
    first: Image.Image | None = None
    for i in range(args.start, args.start + args.frame_count):
        src = Path(args.frames % i)
        if not src.is_file():
            if written == 0:
                raise SystemExit(f"Missing frame: {src}")
            break
        styled = stylize(
            load_frame(src),
            cx=args.cx,
            cy=args.cy,
            crop_size=args.crop_size,
            contrast=args.contrast,
            vignette=args.vignette,
            scrim=args.scrim,
        )
        styled.save(work / f"f_{written:04d}.png")
        if first is None:
            first = styled
        written += 1

    if written < 2 or first is None:
        raise SystemExit(f"Need ≥2 frames, got {written}")

    ART.mkdir(parents=True, exist_ok=True)
    first.save(CANDIDATE_STILL, format="PNG", optimize=True)
    encode_gif(work, CANDIDATE, fps=args.fps)
    print(f"Frames stylized: {written}")
    print(f"Title: {TITLE_TEXT}")
    print(f"Wrote {CANDIDATE_STILL}")
    print(f"Wrote {CANDIDATE} ({CANDIDATE.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
