#!/usr/bin/env python3
"""Build 4x-supersampled CrawlerDozer operator-dashboard textures.

Writes PNGs into Contents/mods/CrawlerDozer/42.20/media/ui/crawlerdozer/:
  dashboard.png              580x168  charcoal trapezoid + CAT-yellow edge trim
  gauge_rpm.png              116x106  260-deg round chrome dial (0-4 x1000 RPM)
  gauge_speed.png            116x106  260-deg round chrome dial (0-40 MPH)
  blade_raise.png            50x28    dash Raise half (top of left-flank well)
  blade_lower.png            50x28    dash Lower half (bottom of left-flank well)
  winch_rocker_off.png       40x54    metallic rocker (unhooked) + REEL
  winch_rocker_ready.png     40x54    metallic rocker (hooked/ready) + REEL
  winch_rocker_on.png        40x54    illuminated green rocker (reeling) + REEL
  cd_winch_hook_on.png       64x64    V-menu toggle: CAT-yellow hook + braided cable
  cd_winch_hook_off.png      64x64    V-menu toggle: muted steel hook + cable (stow/unhook)
  cd_winch_reel_on.png       64x64    V-menu toggle: winch drum + green wind-in arrow
  cd_winch_reel_off.png      64x64    V-menu toggle: muted winch drum, no arrow (stop)
  cd_blade_up.png            64x64    V-menu (legacy pose): raised moldboard
  cd_blade_ground.png        64x64    V-menu (legacy pose): level moldboard at grade
  cd_blade_dig.png           64x64    V-menu (legacy pose): tipped moldboard
  cd_blade_raise.png         64x64    V-menu Raise: ISO tip-up arrow on moldboard
  cd_blade_lower.png         64x64    V-menu Lower: ISO tip-down arrow on moldboard
"""
from __future__ import annotations

import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.dirname(HERE)
OUT = os.path.join(MOD, "Contents", "mods", "CrawlerDozer", "42.20", "media", "ui", "crawlerdozer")

SS = 4  # 4x supersampling for crisp bezels, diagonal trim, and icons

# Palette (spirit of vanilla PZ charcoal + CAT industrial yellow accent)
CHARCOAL_TOP = (56, 56, 56)
CHARCOAL_BOT = (36, 36, 36)
YELLOW_TRIM = (224, 172, 28, 255)
WELL_FILL = (8, 8, 8, 255)
WELL_RIM = (22, 22, 22, 255)
WELL_HILITE = (70, 70, 70, 180)
FACE_BLACK = (6, 6, 6, 255)
TICK_WHITE = (238, 238, 238, 255)
LABEL_GREY = (210, 210, 210, 255)
RED_ZONE = (208, 38, 38, 255)

# Shared layout constants (1x px) — matched in OperatorDashboard.lua
DASH_W, DASH_H = 580, 168
LEFT_PILL = (116, 20, 226, 50)
RIGHT_PILL = (354, 20, 464, 50)
GEAR_WELL = (70, 54, 104, 84)
BLADE_WELL = (52, 92, 106, 156)     # 54x64
IGNITION_CENTER = (498, 74)
WINCH_WELL = (476, 100, 520, 158)   # 44x58

GAUGE_W, GAUGE_H = 116, 106
GAUGE_MIN_DEG = 140.0
GAUGE_MAX_DEG = 400.0


def ensure_out():
    os.makedirs(OUT, exist_ok=True)


def load_font(size: int, bold: bool = False):
    candidates = (
        (
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
            "/System/Library/Fonts/Supplemental/Arial.ttf",
        )
        if bold
        else (
            "/System/Library/Fonts/Supplemental/Arial.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
            "/Library/Fonts/Arial.ttf",
        )
    )
    for path in candidates:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size)
            except Exception:
                pass
    return ImageFont.load_default()


def downsample(img: Image.Image, w: int, h: int) -> Image.Image:
    return img.resize((w, h), Image.Resampling.LANCZOS)


def draw_centered_text(draw: ImageDraw.ImageDraw, cx: float, cy: float, text: str, font, fill):
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    draw.text((cx - tw / 2 - bbox[0], cy - th / 2 - bbox[1]), text, fill=fill, font=font)


def trapezoid_poly(w: int, h: int, top_inset: float, bot_inset: float, top_y: float, corner_r: float):
    """Return polygon points for a trapezoid with smooth rounded top corners."""
    pts = [(bot_inset, h)]
    # Left slope: from (bot_inset, h) to (top_inset, top_y)
    # Approximate rounded top-left corner along arc
    dx = top_inset - bot_inset
    dy = top_y - h
    slope_len = math.hypot(dx, dy)
    ux, uy = dx / slope_len, dy / slope_len  # unit vector up-right along left slope

    # Left corner tangent points
    p_l1 = (top_inset - ux * corner_r, top_y - uy * corner_r)
    p_l2 = (top_inset + corner_r, top_y)
    # Quadratic Bezier with control (top_inset, top_y)
    steps = 16
    for i in range(steps + 1):
        t = i / steps
        x = (1 - t) ** 2 * p_l1[0] + 2 * (1 - t) * t * top_inset + t ** 2 * p_l2[0]
        y = (1 - t) ** 2 * p_l1[1] + 2 * (1 - t) * t * top_y + t ** 2 * p_l2[1]
        pts.append((x, y))

    # Right corner (mirror)
    r_top = w - top_inset
    r_bot = w - bot_inset
    p_r1 = (r_top - corner_r, top_y)
    p_r2 = (r_top + ux * corner_r, top_y - uy * corner_r)
    for i in range(steps + 1):
        t = i / steps
        x = (1 - t) ** 2 * p_r1[0] + 2 * (1 - t) * t * r_top + t ** 2 * p_r2[0]
        y = (1 - t) ** 2 * p_r1[1] + 2 * (1 - t) * t * top_y + t ** 2 * p_r2[1]
        pts.append((x, y))

    pts.append((r_bot, h))
    return pts


def build_dashboard():
    W, H = DASH_W * SS, DASH_H * SS
    top_inset = 76 * SS
    bot_inset = 12 * SS
    top_y = 4 * SS
    corner_r = 14 * SS

    outer_pts = trapezoid_poly(W, H, top_inset, bot_inset, top_y, corner_r)
    inner_pts = trapezoid_poly(W, H, top_inset + 2 * SS, bot_inset + 2.5 * SS, top_y + 2.5 * SS, corner_r - 1.5 * SS)

    # Mask for outer shell
    outer_mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(outer_mask).polygon(outer_pts, fill=255)

    # Vertical charcoal gradient fill
    grad = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(grad)
    for y in range(H):
        t = y / max(1, H - 1)
        # subtle convex dash lip near top
        boost = max(0.0, 1.0 - abs(y - 10 * SS) / (12 * SS)) * 12
        r = int(min(255, CHARCOAL_TOP[0] + (CHARCOAL_BOT[0] - CHARCOAL_TOP[0]) * t + boost))
        g = int(min(255, CHARCOAL_TOP[1] + (CHARCOAL_BOT[1] - CHARCOAL_TOP[1]) * t + boost))
        b = int(min(255, CHARCOAL_TOP[2] + (CHARCOAL_BOT[2] - CHARCOAL_TOP[2]) * t + boost))
        gd.line([(0, y), (W, y)], fill=(r, g, b, 255))

    body = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    body.paste(grad, (0, 0), outer_mask)

    d = ImageDraw.Draw(body)
    # Continuous CAT-yellow pinstripe around left slope, top, and right slope
    # Inset slightly inside outer rim so outer dark edge stays crisp
    trim_pts = trapezoid_poly(W, H, top_inset + 1.2 * SS, bot_inset + 1.2 * SS, top_y + 1.5 * SS, corner_r - 1.0 * SS)
    d.line(trim_pts, fill=YELLOW_TRIM, width=int(2.6 * SS), joint="curve")

    # Subtle inner shadow under top yellow line
    d.line(inner_pts[1:-1], fill=(20, 20, 20, 120), width=int(1.2 * SS), joint="curve")

    # Helper for recessed black wells
    def draw_well(box, radius):
        x0, y0, x1, y1 = [v * SS for v in box]
        r = radius * SS
        # bottom highlight lip
        d.rounded_rectangle([x0 - SS, y0 - SS, x1 + SS, y1 + SS], radius=r + SS, fill=WELL_HILITE)
        d.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=WELL_FILL, outline=WELL_RIM, width=SS)

    draw_well(LEFT_PILL, 7)
    draw_well(RIGHT_PILL, 7)
    draw_well(GEAR_WELL, 6)
    draw_well(BLADE_WELL, 8)
    draw_well(WINCH_WELL, 6)

    # Subtle recessed ring behind ignition switch
    ix, iy = IGNITION_CENTER[0] * SS, IGNITION_CENTER[1] * SS
    ir = 24 * SS
    d.ellipse([ix - ir - SS, iy - ir - SS, ix + ir + SS, iy + ir + SS], fill=(72, 72, 72, 160))
    d.ellipse([ix - ir, iy - ir, ix + ir, iy + ir], fill=(24, 24, 24, 255), outline=(14, 14, 14, 255), width=SS)

    # Subtle bottom edge darkening
    d.rectangle([0, H - 3 * SS, W, H], fill=(18, 18, 18, 120))

    # Re-clip alpha cleanly to outer_mask
    r_ch, g_ch, b_ch, a_ch = body.split()
    body = Image.merge("RGBA", (r_ch, g_ch, b_ch, ImageChops.multiply(a_ch, outer_mask)))

    out = downsample(body, DASH_W, DASH_H)
    out.save(os.path.join(OUT, "cd_hud_panel.png"))


def build_round_gauge(
    filename: str,
    majors: list[int],
    minor_per_seg: int,
    title_top: str | None,
    title_bot: str | None,
    red_from_val: float | None = None,
    red_to_val: float | None = None,
):
    """260-degree flat-bottom chrome dial matching vanilla PZ + user mockup."""
    W, H = GAUGE_W * SS, GAUGE_H * SS
    cx, cy = W / 2, 58 * SS
    outer_r = 54 * SS
    mid_r = 50.5 * SS
    inner_r = 47.5 * SS
    flat_y = 102 * SS  # flat chord near bottom of chrome bezel

    # Build chrome ring gradient (diagonal metallic sheen like vanilla fuel/RPM)
    chrome_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    px = chrome_layer.load()
    for y in range(H):
        for x in range(W):
            dx = (x - cx) / outer_r
            dy = (y - cy) / outer_r
            # Bright top-left & bottom-right highlights, darker mid-band
            ang = math.atan2(dy, dx)
            sheen = 0.5 + 0.5 * math.cos(2 * (ang + math.pi * 0.25))
            v = int(115 + 125 * sheen)
            px[x, y] = (v, v, v, 255)

    # Outer bezel shape: circle clipped cleanly at flat_y with rounded bottom corners
    bezel_mask = Image.new("L", (W, H), 0)
    bm = ImageDraw.Draw(bezel_mask)
    bm.ellipse([cx - outer_r, cy - outer_r, cx + outer_r, cy + outer_r], fill=255)
    bm.rectangle([0, flat_y, W, H], fill=0)

    # Inner black face shape
    face_mask = Image.new("L", (W, H), 0)
    fm = ImageDraw.Draw(face_mask)
    fm.ellipse([cx - inner_r, cy - inner_r, cx + inner_r, cy + inner_r], fill=255)
    fm.rectangle([0, flat_y - 3.5 * SS, W, H], fill=0)

    # Compose outer bezel + dark bevel + black face
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    img.paste(chrome_layer, (0, 0), bezel_mask)

    d = ImageDraw.Draw(img)
    # Bottom chrome bar along flat chord
    chord_half = math.sqrt(max(0.0, outer_r ** 2 - (flat_y - cy) ** 2))
    d.rectangle([cx - chord_half, flat_y - 4 * SS, cx + chord_half, flat_y], fill=(165, 165, 165, 255))

    # Inner dark shadow ring inside chrome
    inner_bevel = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ib = ImageDraw.Draw(inner_bevel)
    ib.ellipse([cx - mid_r, cy - mid_r, cx + mid_r, cy + mid_r], fill=(52, 52, 52, 255))
    ib.rectangle([0, flat_y - 2.5 * SS, W, H], fill=0)
    img = Image.alpha_composite(img, inner_bevel)

    # Pure black dial face
    face_layer = Image.new("RGBA", (W, H), FACE_BLACK)
    img.paste(face_layer, (0, 0), face_mask)

    # Re-mask to clean bezel silhouette
    r_ch, g_ch, b_ch, a_ch = img.split()
    img = Image.merge("RGBA", (r_ch, g_ch, b_ch, ImageChops.multiply(a_ch, bezel_mask)))

    d = ImageDraw.Draw(img)

    # White inner scale arc
    arc_r = inner_r - 3.5 * SS
    arc_box = [cx - arc_r, cy - arc_r, cx + arc_r, cy + arc_r]
    val_min, val_max = float(majors[0]), float(majors[-1])

    def val_to_deg(v: float) -> float:
        t = (v - val_min) / max(1e-6, val_max - val_min)
        return GAUGE_MIN_DEG + (GAUGE_MAX_DEG - GAUGE_MIN_DEG) * t

    # Draw white arc up to redline (or full arc)
    white_end_deg = val_to_deg(red_from_val) if red_from_val is not None else GAUGE_MAX_DEG
    d.arc(arc_box, start=GAUGE_MIN_DEG, end=white_end_deg, fill=TICK_WHITE, width=int(1.6 * SS))
    if red_from_val is not None:
        red_end_deg = val_to_deg(red_to_val if red_to_val is not None else val_max)
        d.arc(arc_box, start=white_end_deg, end=red_end_deg, fill=RED_ZONE, width=int(2.2 * SS))

    f_num = load_font(int(10.0 * SS), bold=False)
    f_sub = load_font(int(8.0 * SS), bold=False)

    # Minor ticks
    total_segs = (len(majors) - 1) * minor_per_seg
    for k in range(total_segs + 1):
        if k % minor_per_seg == 0:
            continue
        v = val_min + (val_max - val_min) * (k / total_segs)
        ang = math.radians(val_to_deg(v))
        col = RED_ZONE if (red_from_val is not None and v >= red_from_val) else TICK_WHITE
        x0 = cx + math.cos(ang) * arc_r
        y0 = cy + math.sin(ang) * arc_r
        x1 = cx + math.cos(ang) * (arc_r - 4.5 * SS)
        y1 = cy + math.sin(ang) * (arc_r - 4.5 * SS)
        d.line([(x0, y0), (x1, y1)], fill=col, width=int(1.3 * SS))

    # Major ticks + numbers
    for v in majors:
        ang = math.radians(val_to_deg(float(v)))
        col = RED_ZONE if (red_from_val is not None and v >= red_from_val) else TICK_WHITE
        x0 = cx + math.cos(ang) * arc_r
        y0 = cy + math.sin(ang) * arc_r
        x1 = cx + math.cos(ang) * (arc_r - 8.5 * SS)
        y1 = cy + math.sin(ang) * (arc_r - 8.5 * SS)
        d.line([(x0, y0), (x1, y1)], fill=col, width=int(1.9 * SS))

        # Skip printing the final redline number if it's purely a red zone cap (looks cleaner like mockup)
        if red_from_val is not None and v == majors[-1]:
            continue
        lr = arc_r - 16.0 * SS
        tx = cx + math.cos(ang) * lr
        ty = cy + math.sin(ang) * lr
        draw_centered_text(d, tx, ty, str(v), f_num, TICK_WHITE)

    if title_top:
        draw_centered_text(d, cx, cy - 13 * SS, title_top, f_sub, LABEL_GREY)
    if title_bot:
        draw_centered_text(d, cx, cy + 27 * SS, title_bot, f_sub, LABEL_GREY)

    # Small dark center hub cap (needle pivots here)
    hub_r = 3.2 * SS
    d.ellipse([cx - hub_r, cy - hub_r, cx + hub_r, cy + hub_r], fill=(40, 40, 40, 255), outline=(90, 90, 90, 255), width=SS)

    out = downsample(img, GAUGE_W, GAUGE_H)
    out.save(os.path.join(OUT, filename))


def build_gauges():
    build_round_gauge(
        "gauge_rpm.png",
        majors=[0, 1, 2, 3, 4],
        minor_per_seg=2,
        title_top=None,
        title_bot="x1000 RPM",
        red_from_val=3.0,
        red_to_val=4.0,
    )
    build_round_gauge(
        "gauge_speed.png",
        majors=[0, 10, 20, 30, 40],
        minor_per_seg=2,
        title_top=None,
        title_bot="MPH",
        red_from_val=None,
    )


def build_blade_action_half(kind: str):
    """50x28 Raise (top) / Lower (bottom) dash button for the left-flank well."""
    W, H = 50 * SS, 28 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    white = (242, 242, 242, 255)
    dim = (160, 160, 160, 255)

    # Dark well plate
    d.rounded_rectangle(
        [1 * SS, 1 * SS, W - 1 * SS, H - 1 * SS],
        radius=3 * SS,
        fill=(28, 28, 28, 255),
        outline=(78, 78, 78, 255),
        width=SS,
    )

    cx = W / 2
    # Chevron: Raise points up, Lower points down
    if kind == "raise":
        tip_y = 7 * SS
        base_y = 15 * SS
        d.polygon(
            [(cx, tip_y), (cx - 10 * SS, base_y), (cx + 10 * SS, base_y)],
            fill=white,
        )
        label = "RAISE"
        label_y = 22 * SS
    else:
        tip_y = 16 * SS
        base_y = 8 * SS
        d.polygon(
            [(cx, tip_y), (cx - 10 * SS, base_y), (cx + 10 * SS, base_y)],
            fill=white,
        )
        label = "LOWER"
        label_y = 22.5 * SS

    f = load_font(int(7.5 * SS), bold=True)
    draw_centered_text(d, cx, label_y, label, f, dim)

    out = downsample(img, 50, 28)
    out.save(os.path.join(OUT, f"blade_{kind}.png"))


def build_blades():
    build_blade_action_half("raise")
    build_blade_action_half("lower")


def build_winch_rocker(state: str):
    """40x54 shaded vertical metallic rocker switch + REEL label."""
    W, H = 40 * SS, 54 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Outer dark housing
    d.rounded_rectangle(
        [1 * SS, 1 * SS, W - 1 * SS, H - 1 * SS],
        radius=5 * SS,
        fill=(34, 34, 34, 255),
        outline=(86, 86, 86, 255),
        width=SS,
    )
    # Recessed switch slot
    px0, py0, px1, py1 = 6 * SS, 5 * SS, W - 6 * SS, 37 * SS
    d.rounded_rectangle(
        [px0 - SS, py0 - SS, px1 + SS, py1 + SS],
        radius=3 * SS,
        fill=(12, 12, 12, 255),
    )

    # Shaded rocker paddle gradient
    paddle = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    pd = ImageDraw.Draw(paddle)
    ph = max(1, py1 - py0)
    for y in range(py0, py1):
        t = (y - py0) / ph
        if state == "on":
            # Flipped UP: bright glowing green top, shaded metallic lower half
            if t < 0.35:
                r, g, b = int(75 + 45 * (1 - t / 0.35)), int(205 + 35 * (1 - t / 0.35)), int(85 + 35 * (1 - t / 0.35))
            else:
                s = (t - 0.35) / 0.65
                v = int(145 - 95 * s)
                r, g, b = v, int(v * 1.08), v
        else:
            # Tilted DOWN (off / ready): bright metallic bevel at top, dark recessed lower half
            v = int(205 * (1 - t) ** 1.45 + 32)
            r = g = b = v
        pd.line([(px0, y), (px1, y)], fill=(r, g, b, 255))

    pmask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(pmask).rounded_rectangle([px0, py0, px1, py1], radius=2.5 * SS, fill=255)
    img.paste(paddle, (0, 0), pmask)

    d = ImageDraw.Draw(img)
    d.rounded_rectangle([px0, py0, px1, py1], radius=2.5 * SS, outline=(170, 170, 170, 210), width=SS)

    # Subtle status pip on the upper paddle face
    if state == "ready":
        # Hooked & ready to reel: crisp amber/yellow ready bar
        d.rounded_rectangle([px0 + 4 * SS, py0 + 3 * SS, px1 - 4 * SS, py0 + 6.5 * SS], radius=SS, fill=(235, 185, 40, 255))
    elif state == "on":
        # Actively reeling: bright green bar
        d.rounded_rectangle([px0 + 4 * SS, py0 + 3 * SS, px1 - 4 * SS, py0 + 7 * SS], radius=SS, fill=(130, 255, 130, 255))

    # Crisp REEL label in lower housing band
    f = load_font(int(8.5 * SS), bold=True)
    text_col = (140, 245, 140, 255) if state == "on" else ((240, 200, 80, 255) if state == "ready" else (225, 225, 225, 255))
    draw_centered_text(d, W / 2, 45.5 * SS, "REEL", f, text_col)

    out = downsample(img, 40, 54)
    out.save(os.path.join(OUT, f"winch_rocker_{state}.png"))


def build_winch():
    for st in ("off", "ready", "on"):
        build_winch_rocker(st)


def _cubic_bezier_samples(p0, p1, p2, p3, steps: int = 64):
    """Return list of (x, y, nx, ny, t) along a cubic Bezier curve."""
    raw = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1.0 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        raw.append((x, y, t))
    out = []
    for i, (x, y, t) in enumerate(raw):
        i0 = max(0, i - 1)
        i1 = min(steps, i + 1)
        tx = raw[i1][0] - raw[i0][0]
        ty = raw[i1][1] - raw[i0][1]
        tl = math.hypot(tx, ty) or 1.0
        # Unit normal pointing to the "left/top" of travel
        nx, ny = -ty / tl, tx / tl
        out.append((x, y, nx, ny, t))
    return out


def _draw_var_stroke(draw: ImageDraw.ImageDraw, samples, radius_fn, fill):
    """Stroke a sampled curve with smoothly varying radius using overlapping disks/quads."""
    for i in range(len(samples) - 1):
        x0, y0, nx0, ny0, t0 = samples[i]
        x1, y1, nx1, ny1, t1 = samples[i + 1]
        r0 = radius_fn(t0)
        r1 = radius_fn(t1)
        poly = [
            (x0 + nx0 * r0, y0 + ny0 * r0),
            (x1 + nx1 * r1, y1 + ny1 * r1),
            (x1 - nx1 * r1, y1 - ny1 * r1),
            (x0 - nx0 * r0, y0 - ny0 * r0),
        ]
        draw.polygon(poly, fill=fill)
        draw.ellipse([x0 - r0, y0 - r0, x0 + r0, y0 + r0], fill=fill)
    x_last, y_last, _, _, t_last = samples[-1]
    rl = radius_fn(t_last)
    draw.ellipse([x_last - rl, y_last - rl, x_last + rl, y_last + rl], fill=fill)


def _dilate_alpha_round(alpha: Image.Image, radius: float) -> Image.Image:
    """Smooth circular alpha dilation for crisp PZ white sticker outlines."""
    w, h = alpha.size
    out = alpha.copy()
    rings = [
        (radius, 24),
        (radius * 0.6, 16),
    ]
    for r, n in rings:
        for k in range(n):
            ang = 2.0 * math.pi * k / n
            dx = int(round(math.cos(ang) * r))
            dy = int(round(math.sin(ang) * r))
            shifted = ImageChops.offset(alpha, dx, dy)
            # Clear wraparound edges
            sd = ImageDraw.Draw(shifted)
            if dx > 0:
                sd.rectangle([0, 0, dx, h], fill=0)
            elif dx < 0:
                sd.rectangle([w + dx, 0, w, h], fill=0)
            if dy > 0:
                sd.rectangle([0, 0, w, dy], fill=0)
            elif dy < 0:
                sd.rectangle([0, h + dy, w, h], fill=0)
            out = ImageChops.lighter(out, shifted)
    return out


def _apply_pz_sticker_outline(art: Image.Image, outline_px: float = 2.1) -> Image.Image:
    """Wrap shaded icon art in PZ's signature crisp white radial-menu outline."""
    a = art.split()[3]
    halo_a = _dilate_alpha_round(a, outline_px * SS)
    halo = Image.new("RGBA", art.size, (246, 246, 246, 255))
    halo.putalpha(halo_a)
    return Image.alpha_composite(halo, art)


def build_winch_hook_radial(active: bool):
    """64x64 V-menu toggle: forged recovery clevis hook with braided steel cable attached."""
    W, H = 64 * SS, 64 * SS
    art = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(art)

    ink = (20, 20, 22, 255)
    if active:
        body_main = (232, 178, 28, 255)
        body_hi = (254, 222, 102, 255)
        body_sh = (150, 104, 14, 255)
        cable_mid = (162, 168, 176, 255)
        cable_hi = (224, 230, 236, 255)
        cable_sh = (82, 86, 94, 255)
        ferrule_col = (190, 196, 204, 255)
        latch_col = (212, 218, 224, 255)
    else:
        body_main = (132, 134, 138, 255)
        body_hi = (168, 170, 176, 255)
        body_sh = (78, 80, 84, 255)
        cable_mid = (118, 120, 124, 255)
        cable_hi = (156, 158, 162, 255)
        cable_sh = (66, 68, 72, 255)
        ferrule_col = (136, 138, 142, 255)
        latch_col = (154, 156, 160, 255)

    # 1. Braided steel winch cable sweeping cleanly from top-left into the hook ferrule
    cable_pts = _cubic_bezier_samples(
        (5.5 * SS, 7.0 * SS),
        (11.5 * SS, 13.0 * SS),
        (17.5 * SS, 14.0 * SS),
        (24.5 * SS, 21.5 * SS),
        steps=56,
    )
    cable_r = 2.25 * SS
    _draw_var_stroke(d, cable_pts, lambda t: cable_r + 1.45 * SS, ink)
    _draw_var_stroke(d, cable_pts, lambda t: cable_r, cable_sh)
    # Upper cylinder light band shifted along normal
    hi_pts = [(x - nx * 0.55 * SS, y - ny * 0.55 * SS, nx, ny, t) for (x, y, nx, ny, t) in cable_pts]
    _draw_var_stroke(d, hi_pts, lambda t: cable_r * 0.68, cable_mid)
    spec_pts = [(x - nx * 0.95 * SS, y - ny * 0.95 * SS, nx, ny, t) for (x, y, nx, ny, t) in cable_pts]
    _draw_var_stroke(d, spec_pts, lambda t: cable_r * 0.30, cable_hi)

    # Diagonal braided wire-rope twist marks along the cable
    for idx in range(4, len(cable_pts) - 5, 6):
        x, y, nx, ny, _ = cable_pts[idx]
        # Tangent vector is (ny, -nx)
        tx, ty = ny, -nx
        a = (x + nx * (cable_r * 0.85) - tx * (1.05 * SS), y + ny * (cable_r * 0.85) - ty * (1.05 * SS))
        b = (x - nx * (cable_r * 0.85) + tx * (1.05 * SS), y - ny * (cable_r * 0.85) + ty * (1.05 * SS))
        d.line([a, b], fill=cable_sh, width=int(1.15 * SS))
        # Tiny bright strand ridge right beside groove
        a2 = (a[0] + tx * 0.95 * SS, a[1] + ty * 0.95 * SS)
        b2 = (b[0] + tx * 0.95 * SS, b[1] + ty * 0.95 * SS)
        d.line([a2, b2], fill=cable_hi, width=int(0.70 * SS))

    # 2. Crimped steel ferrule collar joining cable to hook eye
    fx, fy, fnx, fny, _ = cable_pts[-6]
    ftx, fty = fny, -fnx
    fl, fw = 2.9 * SS, 3.1 * SS

    def _ferrule_poly(el, ew):
        return [
            (fx - ftx * el + fnx * ew, fy - fty * el + fny * ew),
            (fx + ftx * el + fnx * ew, fy + fty * el + fny * ew),
            (fx + ftx * el - fnx * ew, fy + fty * el - fny * ew),
            (fx - ftx * el - fnx * ew, fy - fty * el - fny * ew),
        ]

    d.polygon(_ferrule_poly(fl + 1.3 * SS, fw + 1.3 * SS), fill=ink)
    d.polygon(_ferrule_poly(fl, fw), fill=ferrule_col)
    # Crimp groove in center of ferrule
    d.line(
        [(fx + fnx * fw, fy + fny * fw), (fx - fnx * fw, fy - fny * fw)],
        fill=cable_sh,
        width=int(1.2 * SS),
    )

    # 3. Forged recovery J-hook body (two joined Beziers: shank->belly, belly->tapered tip)
    seg1 = _cubic_bezier_samples(
        (30.5 * SS, 29.0 * SS),
        (25.0 * SS, 41.5 * SS),
        (29.0 * SS, 54.0 * SS),
        (41.5 * SS, 53.5 * SS),
        steps=44,
    )
    seg2 = _cubic_bezier_samples(
        (41.5 * SS, 53.5 * SS),
        (52.5 * SS, 53.0 * SS),
        (56.5 * SS, 41.0 * SS),
        (49.5 * SS, 32.0 * SS),
        steps=44,
    )
    hook_pts = []
    for x, y, nx, ny, t in seg1:
        hook_pts.append((x, y, nx, ny, t * 0.5))
    for x, y, nx, ny, t in seg2[1:]:
        hook_pts.append((x, y, nx, ny, 0.5 + t * 0.5))

    def hook_radius(t: float) -> float:
        # Chunky forged belly around t=0.48, tapering cleanly toward pointed tip at t=1.0
        if t < 0.5:
            return (3.6 + 1.3 * math.sin(t * math.pi)) * SS
        s = (t - 0.5) / 0.5
        return (4.9 * (1.0 - 0.65 * (s**1.35))) * SS

    # Dark outline
    _draw_var_stroke(d, hook_pts, lambda t: hook_radius(t) + 1.6 * SS, ink)
    # Shadowed underside
    _draw_var_stroke(d, hook_pts, hook_radius, body_sh)
    # Main forged CAT-yellow body slightly shifted up-left for 3D bevel
    main_pts = [(x - 0.7 * SS, y - 0.7 * SS, nx, ny, t) for (x, y, nx, ny, t) in hook_pts]
    _draw_var_stroke(d, main_pts, lambda t: hook_radius(t) * 0.84, body_main)
    # Bright forged spine highlight
    ridge_pts = [(x - 1.3 * SS, y - 1.4 * SS, nx, ny, t) for (x, y, nx, ny, t) in hook_pts]
    _draw_var_stroke(d, ridge_pts, lambda t: hook_radius(t) * 0.34, body_hi)

    # 4. Spring steel safety latch across hook throat (from shank to inside tip)
    la = (33.5 * SS, 33.5 * SS)
    lb = (48.0 * SS, 34.5 * SS)
    d.line([la, lb], fill=ink, width=int(3.6 * SS))
    d.line([la, lb], fill=latch_col, width=int(1.8 * SS))
    # Latch pivot pin on shank
    pr = 1.9 * SS
    d.ellipse([la[0] - pr - SS, la[1] - pr - SS, la[0] + pr + SS, la[1] + pr + SS], fill=ink)
    d.ellipse([la[0] - pr, la[1] - pr, la[0] + pr, la[1] + pr], fill=ferrule_col)

    # 5. Forged clevis eye at top of hook (drawn on top of shank/cable join)
    ex, ey = 28.5 * SS, 25.5 * SS
    er_out = 6.2 * SS
    er_in = 2.6 * SS
    d.ellipse([ex - er_out - 1.5 * SS, ey - er_out - 1.5 * SS, ex + er_out + 1.5 * SS, ey + er_out + 1.5 * SS], fill=ink)
    d.ellipse([ex - er_out, ey - er_out, ex + er_out, ey + er_out], fill=body_sh)
    d.ellipse([ex - er_out + 0.6 * SS, ey - er_out + 0.4 * SS, ex + er_out - 1.0 * SS, ey + er_out - 1.2 * SS], fill=body_main)
    # Specular crescent on upper-left of eye
    d.arc([ex - er_out + 1.2 * SS, ey - er_out + 1.0 * SS, ex + er_out - 1.2 * SS, ey + er_out - 1.2 * SS], start=195, end=315, fill=body_hi, width=int(1.4 * SS))
    # Inner dark eye opening + steel shackle pin
    d.ellipse([ex - er_in - 1.0 * SS, ey - er_in - 1.0 * SS, ex + er_in + 1.0 * SS, ey + er_in + 1.0 * SS], fill=ink)
    d.ellipse([ex - er_in, ey - er_in, ex + er_in, ey + er_in], fill=cable_sh)
    d.ellipse([ex - er_in * 0.55, ey - er_in * 0.55, ex + er_in * 0.45, ey + er_in * 0.45], fill=cable_hi)

    out_hi = _apply_pz_sticker_outline(art, outline_px=2.2)
    out = downsample(out_hi, 64, 64)
    suffix = "on" if active else "off"
    out.save(os.path.join(OUT, f"cd_winch_hook_{suffix}.png"))


def build_winch_reel_radial(active: bool):
    """64x64 V-menu toggle: Cat winch drum; active state adds green wind-in arrow."""
    W, H = 64 * SS, 64 * SS
    art = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(art)

    ink = (20, 20, 22, 255)
    if active:
        flange_main = (232, 178, 28, 255)
        flange_hi = (254, 222, 102, 255)
        flange_sh = (148, 102, 14, 255)
        rope_hi = (224, 230, 236, 255)
        rope_mid = (158, 164, 172, 255)
        rope_sh = (78, 84, 92, 255)
        arrow_fill = (68, 220, 88, 255)
        arrow_hi = (165, 252, 175, 255)
        hub_col = (196, 202, 210, 255)
        # Leave room above for the wind-in arrow
        y_shift = 0.0
    else:
        flange_main = (130, 132, 136, 255)
        flange_hi = (166, 168, 174, 255)
        flange_sh = (76, 78, 82, 255)
        rope_hi = (154, 156, 160, 255)
        rope_mid = (114, 116, 120, 255)
        rope_sh = (64, 66, 70, 255)
        hub_col = (146, 148, 152, 255)
        # Center the idle drum vertically when no arrow is drawn
        y_shift = -5.0 * SS

    # 1. Spool body wrapped with steel wire rope coils
    sx0, sy0, sx1, sy1 = 18 * SS, 29 * SS + y_shift, 46 * SS, 50 * SS + y_shift
    d.rounded_rectangle([sx0 - 1.5 * SS, sy0 - 1.5 * SS, sx1 + 1.5 * SS, sy1 + 1.5 * SS], radius=2 * SS, fill=ink)

    # Draw 6 cylindrical cable coils side by side
    num_coils = 6
    coil_w = (sx1 - sx0) / num_coils
    for i in range(num_coils):
        cx0 = sx0 + i * coil_w
        cx1 = cx0 + coil_w
        # Vertical cylinder shading per coil
        steps = 20
        for j in range(steps):
            t = j / max(1, steps - 1)
            # Cylindrical specular peaking near t = 0.28
            lit = math.exp(-((t - 0.28) / 0.26) ** 2)
            dark = max(0.0, (t - 0.55) / 0.45)
            r = int(rope_mid[0] + (rope_hi[0] - rope_mid[0]) * lit - (rope_mid[0] - rope_sh[0]) * dark)
            g = int(rope_mid[1] + (rope_hi[1] - rope_mid[1]) * lit - (rope_mid[1] - rope_sh[1]) * dark)
            b = int(rope_mid[2] + (rope_hi[2] - rope_mid[2]) * lit - (rope_mid[2] - rope_sh[2]) * dark)
            yy0 = sy0 + (sy1 - sy0) * (j / steps)
            yy1 = sy0 + (sy1 - sy0) * ((j + 1) / steps)
            d.rectangle([cx0 + 0.5 * SS, yy0, cx1 - 0.5 * SS, yy1], fill=(r, g, b, 255))
        # Crisp dark coil divider groove
        if i > 0:
            d.line([(cx0, sy0), (cx0, sy1)], fill=ink, width=int(1.2 * SS))
        # Subtle diagonal wire-rope twist hatch across each coil
        for hy in (0.18, 0.48, 0.78):
            y_mark = sy0 + (sy1 - sy0) * hy
            d.line(
                [(cx0 + 0.8 * SS, y_mark), (cx1 - 0.8 * SS, y_mark + 2.2 * SS)],
                fill=rope_sh,
                width=int(0.8 * SS),
            )

    # Top/bottom spool rim shadow lines
    d.line([(sx0, sy0 + 0.6 * SS), (sx1, sy0 + 0.6 * SS)], fill=ink, width=int(1.2 * SS))
    d.line([(sx0, sy1 - 0.6 * SS), (sx1, sy1 - 0.6 * SS)], fill=ink, width=int(1.2 * SS))

    # 2. Heavy left and right drum flanges
    def draw_flange(fx0, fx1):
        fy0, fy1 = 24 * SS + y_shift, 55 * SS + y_shift
        d.rounded_rectangle([fx0 - 1.5 * SS, fy0 - 1.5 * SS, fx1 + 1.5 * SS, fy1 + 1.5 * SS], radius=3.2 * SS, fill=ink)
        d.rounded_rectangle([fx0, fy0, fx1, fy1], radius=2.4 * SS, fill=flange_sh)
        d.rounded_rectangle([fx0, fy0, fx1 - 0.9 * SS, fy1 - 1.6 * SS], radius=2.2 * SS, fill=flange_main)
        # Bright top cap highlight
        d.rounded_rectangle([fx0 + 0.8 * SS, fy0 + 0.8 * SS, fx1 - 1.2 * SS, fy0 + 5.5 * SS], radius=1.4 * SS, fill=flange_hi)
        # Center steel axle bolt
        bx = (fx0 + fx1) * 0.5
        by = (fy0 + fy1) * 0.5
        br = 2.0 * SS
        d.ellipse([bx - br - 0.8 * SS, by - br - 0.8 * SS, bx + br + 0.8 * SS, by + br + 0.8 * SS], fill=ink)
        d.ellipse([bx - br, by - br, bx + br, by + br], fill=hub_col)

    draw_flange(10.5 * SS, 18.0 * SS)
    draw_flange(46.0 * SS, 53.5 * SS)

    # Outer mounting axle stubs
    for ax0, ax1 in ((7.0 * SS, 10.5 * SS), (53.5 * SS, 57.0 * SS)):
        ay0, ay1 = 36.0 * SS + y_shift, 43.0 * SS + y_shift
        d.rounded_rectangle([ax0 - 1.3 * SS, ay0 - 1.3 * SS, ax1 + 1.3 * SS, ay1 + 1.3 * SS], radius=1.8 * SS, fill=ink)
        d.rounded_rectangle([ax0, ay0, ax1, ay1], radius=1.2 * SS, fill=hub_col)

    # 3. Wind-in arrow only on the active (reel) half of the toggle
    if active:
        arc_pts = _cubic_bezier_samples(
            (16.0 * SS, 19.5 * SS),
            (21.5 * SS, 8.5 * SS),
            (38.5 * SS, 8.0 * SS),
            (45.5 * SS, 15.5 * SS),
            steps=36,
        )
        _draw_var_stroke(d, arc_pts, lambda t: 3.4 * SS, ink)
        _draw_var_stroke(d, arc_pts, lambda t: 2.0 * SS, arrow_fill)
        arc_hi = [(x, y - 0.65 * SS, nx, ny, t) for (x, y, nx, ny, t) in arc_pts]
        _draw_var_stroke(d, arc_hi, lambda t: 0.75 * SS, arrow_hi)

        # Crisp triangular arrowhead at end of arc pointing down-right into the drum
        ex, ey, enx, eny, _ = arc_pts[-1]
        etx, ety = eny, -enx
        tip = (ex + etx * 4.2 * SS, ey + ety * 4.2 * SS)
        back = (ex - etx * 2.2 * SS, ey - ety * 2.2 * SS)
        wing = 4.6 * SS
        head_out = [
            (tip[0] + etx * 1.8 * SS, tip[1] + ety * 1.8 * SS),
            (back[0] + enx * (wing + 1.8 * SS) - etx * 1.2 * SS, back[1] + eny * (wing + 1.8 * SS) - ety * 1.2 * SS),
            (back[0] - enx * (wing + 1.8 * SS) - etx * 1.2 * SS, back[1] - eny * (wing + 1.8 * SS) - ety * 1.2 * SS),
        ]
        head_in = [
            tip,
            (back[0] + enx * wing, back[1] + eny * wing),
            (back[0] - enx * wing, back[1] - eny * wing),
        ]
        d.polygon(head_out, fill=ink)
        d.polygon(head_in, fill=arrow_fill)

    out_hi = _apply_pz_sticker_outline(art, outline_px=2.2)
    out = downsample(out_hi, 64, 64)
    suffix = "on" if active else "off"
    out.save(os.path.join(OUT, f"cd_winch_reel_{suffix}.png"))


def build_winch_radial_icons():
    build_winch_hook_radial(True)
    build_winch_hook_radial(False)
    build_winch_reel_radial(True)
    build_winch_reel_radial(False)


def build_blade_radial(kind: str):
    """64x64 V-menu toggle: CAT-yellow side-profile moldboard matching HUD blade art."""
    W, H = 64 * SS, 64 * SS
    art = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(art)

    ink = (20, 20, 22, 255)
    body_main = (232, 178, 28, 255)
    body_hi = (254, 222, 102, 255)
    body_sh = (150, 104, 14, 255)
    steel = (196, 202, 210, 255)
    steel_sh = (96, 100, 108, 255)
    grade = (168, 172, 178, 255)
    cue = (68, 220, 88, 255)
    cue_hi = (165, 252, 175, 255)

    # Match HUD blade_tile pose offsets, scaled into a centered 64px frame.
    if kind == "up":
        dy = -10.0 * SS
        pitch = -0.12
    elif kind == "ground":
        dy = 0.0
        pitch = 0.0
    else:  # dig
        dy = 5.0 * SS
        pitch = 0.22

    gy = 38 * SS
    # Grade line (dig cuts a shallow notch under the cutting edge)
    if kind == "dig":
        d.line(
            [
                (6 * SS, gy),
                (16 * SS, gy),
                (20 * SS, gy + 5 * SS),
                (30 * SS, gy + 5 * SS),
                (34 * SS, gy),
                (58 * SS, gy),
            ],
            fill=ink,
            width=int(2.6 * SS),
        )
        d.line(
            [
                (6 * SS, gy),
                (16 * SS, gy),
                (20 * SS, gy + 5 * SS),
                (30 * SS, gy + 5 * SS),
                (34 * SS, gy),
                (58 * SS, gy),
            ],
            fill=grade,
            width=int(1.5 * SS),
        )
    else:
        d.line([(6 * SS, gy), (58 * SS, gy)], fill=ink, width=int(2.6 * SS))
        d.line([(6 * SS, gy), (58 * SS, gy)], fill=grade, width=int(1.5 * SS))

    ox, oy = 22 * SS, gy + dy

    def rot(px, py):
        c, s = math.cos(pitch), math.sin(pitch)
        return (ox + px * c - py * s, oy + px * s + py * c)

    # Moldboard centerline: concave C facing left (same as HUD blade_tile).
    blade_spine = _cubic_bezier_samples(
        rot(-6 * SS, -18 * SS),
        rot(-1 * SS, -15 * SS),
        rot(2 * SS, -7 * SS),
        rot(-4 * SS, 1 * SS),
        steps=48,
    )

    def blade_radius(t):
        # Slightly thicker mid-face, taper at tip and cutting edge.
        return (3.6 + 1.1 * math.sin(t * math.pi)) * SS

    _draw_var_stroke(d, blade_spine, lambda t: blade_radius(t) + 1.7 * SS, ink)
    _draw_var_stroke(d, blade_spine, blade_radius, body_sh)
    hi_pts = [(x - nx * 0.7 * SS, y - ny * 0.7 * SS, nx, ny, t) for (x, y, nx, ny, t) in blade_spine]
    _draw_var_stroke(d, hi_pts, lambda t: blade_radius(t) * 0.72, body_main)
    spec_pts = [(x - nx * 1.2 * SS, y - ny * 1.2 * SS, nx, ny, t) for (x, y, nx, ny, t) in blade_spine]
    _draw_var_stroke(d, spec_pts, lambda t: blade_radius(t) * 0.28, body_hi)

    # Push beam + lift strut + rear C-frame pin (HUD silhouette).
    beam_back = rot(26 * SS, -5 * SS)
    beam_low = rot(1 * SS, -3 * SS)
    beam_hi = rot(1 * SS, -13 * SS)
    strut_top = rot(20 * SS, -15 * SS)

    def draw_arm(a, b, ink_w, steel_w):
        d.line([a, b], fill=ink, width=int(ink_w))
        d.line([a, b], fill=steel_sh, width=int(steel_w + 0.8 * SS))
        d.line([a, b], fill=steel, width=int(steel_w))

    draw_arm(beam_low, beam_back, 4.4 * SS, 2.4 * SS)
    draw_arm(beam_hi, strut_top, 3.4 * SS, 1.7 * SS)
    draw_arm(strut_top, beam_back, 3.0 * SS, 1.4 * SS)

    tr = 3.4 * SS
    d.ellipse(
        [beam_back[0] - tr - 1.4 * SS, beam_back[1] - tr - 1.4 * SS,
         beam_back[0] + tr + 1.4 * SS, beam_back[1] + tr + 1.4 * SS],
        fill=ink,
    )
    d.ellipse(
        [beam_back[0] - tr, beam_back[1] - tr, beam_back[0] + tr, beam_back[1] + tr],
        fill=steel,
    )
    d.ellipse(
        [beam_back[0] - tr * 0.4, beam_back[1] - tr * 0.4,
         beam_back[0] + tr * 0.4, beam_back[1] + tr * 0.4],
        fill=ink,
    )

    # Compact green chevron cue clear of the moldboard (up / dig only).
    if kind == "up":
        ax, ay = 46 * SS, 14 * SS
        tip = (ax, ay - 7 * SS)
        left = (ax - 6.5 * SS, ay + 1 * SS)
        right = (ax + 6.5 * SS, ay + 1 * SS)
        d.polygon([tip, left, right], fill=ink)
        d.polygon(
            [(ax, ay - 5.2 * SS), (ax - 4.6 * SS, ay), (ax + 4.6 * SS, ay)],
            fill=cue,
        )
        d.line([(ax - 2.4 * SS, ay - 1.2 * SS), (ax + 2.4 * SS, ay - 1.2 * SS)], fill=cue_hi, width=int(1.0 * SS))
    elif kind == "dig":
        ax, ay = 46 * SS, 52 * SS
        tip = (ax, ay + 7 * SS)
        left = (ax - 6.5 * SS, ay - 1 * SS)
        right = (ax + 6.5 * SS, ay - 1 * SS)
        d.polygon([tip, left, right], fill=ink)
        d.polygon(
            [(ax, ay + 5.2 * SS), (ax - 4.6 * SS, ay), (ax + 4.6 * SS, ay)],
            fill=cue,
        )
        d.line([(ax - 2.4 * SS, ay + 1.2 * SS), (ax + 2.4 * SS, ay + 1.2 * SS)], fill=cue_hi, width=int(1.0 * SS))

    out_hi = _apply_pz_sticker_outline(art, outline_px=2.2)
    out = downsample(out_hi, 64, 64)
    out.save(os.path.join(OUT, f"cd_blade_{kind}.png"))


def build_blade_radial_icons():
    build_blade_radial("up")
    build_blade_radial("ground")
    build_blade_radial("dig")
    build_blade_action_radial("raise")
    build_blade_action_radial("lower")


def build_blade_action_radial(kind: str):
    """64x64 ISO-style dozer blade raise/lower: moldboard + tip arrow (not hinge).

    Matches CAT/ISO 7000-1452 (raise) / 1453 (lower) reading: motion cue sits
    on the cutting edge — arrow above tip for raise, below tip for lower.
    """
    W, H = 64 * SS, 64 * SS
    art = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(art)

    ink = (20, 20, 22, 255)
    body_main = (232, 178, 28, 255)
    body_hi = (254, 222, 102, 255)
    body_sh = (150, 104, 14, 255)
    steel = (196, 202, 210, 255)
    grade = (168, 172, 178, 255)
    cue = (68, 220, 88, 255)
    cue_hi = (165, 252, 175, 255)

    gy = 36 * SS
    d.line([(8 * SS, gy), (56 * SS, gy)], fill=ink, width=int(2.6 * SS))
    d.line([(8 * SS, gy), (56 * SS, gy)], fill=grade, width=int(1.5 * SS))

    # Level moldboard (no pitch rotation) — tip on the left, brief push stubs right.
    ox, oy = 26 * SS, gy

    blade_spine = _cubic_bezier_samples(
        (ox - 8 * SS, oy - 16 * SS),
        (ox - 2 * SS, oy - 14 * SS),
        (ox + 2 * SS, oy - 6 * SS),
        (ox - 3 * SS, oy + 1 * SS),
        steps=48,
    )

    def blade_radius(t):
        return (3.6 + 1.1 * math.sin(t * math.pi)) * SS

    _draw_var_stroke(d, blade_spine, lambda t: blade_radius(t) + 1.7 * SS, ink)
    _draw_var_stroke(d, blade_spine, blade_radius, body_sh)
    hi_pts = [(x - nx * 0.7 * SS, y - ny * 0.7 * SS, nx, ny, t) for (x, y, nx, ny, t) in blade_spine]
    _draw_var_stroke(d, hi_pts, lambda t: blade_radius(t) * 0.72, body_main)
    spec_pts = [(x - nx * 1.2 * SS, y - ny * 1.2 * SS, nx, ny, t) for (x, y, nx, ny, t) in blade_spine]
    _draw_var_stroke(d, spec_pts, lambda t: blade_radius(t) * 0.28, body_hi)

    # Short mute stubs only — enough to read “blade assembly,” no hinge cue.
    stub_a = (ox + 2 * SS, oy - 4 * SS)
    stub_b = (ox + 14 * SS, oy - 5 * SS)
    d.line([stub_a, stub_b], fill=ink, width=int(3.2 * SS))
    d.line([stub_a, stub_b], fill=steel, width=int(1.8 * SS))

    # Anchor arrows on the moldboard tip: top of face for raise, cutting edge for lower.
    top_x, top_y = blade_spine[0][0], blade_spine[0][1]
    bot_x, bot_y = blade_spine[-1][0], blade_spine[-1][1]
    for x, y, *_ in blade_spine:
        if y < top_y:
            top_x, top_y = x, y
        if y > bot_y:
            bot_x, bot_y = x, y

    if kind == "raise":
        ax, ay = top_x - 1 * SS, top_y - 10 * SS
        tip = (ax, ay - 7 * SS)
        left = (ax - 6.5 * SS, ay + 1.2 * SS)
        right = (ax + 6.5 * SS, ay + 1.2 * SS)
        d.polygon([tip, left, right], fill=ink)
        d.polygon(
            [(ax, ay - 5.2 * SS), (ax - 4.6 * SS, ay), (ax + 4.6 * SS, ay)],
            fill=cue,
        )
        d.line([(ax - 2.4 * SS, ay - 1.0 * SS), (ax + 2.4 * SS, ay - 1.0 * SS)], fill=cue_hi, width=int(1.0 * SS))
    else:  # lower — arrow under the cutting edge at grade
        ax, ay = bot_x - 1 * SS, max(bot_y, gy) + 8 * SS
        tip = (ax, ay + 7 * SS)
        left = (ax - 6.5 * SS, ay - 1.2 * SS)
        right = (ax + 6.5 * SS, ay - 1.2 * SS)
        d.polygon([tip, left, right], fill=ink)
        d.polygon(
            [(ax, ay + 5.2 * SS), (ax - 4.6 * SS, ay), (ax + 4.6 * SS, ay)],
            fill=cue,
        )
        d.line([(ax - 2.4 * SS, ay + 1.0 * SS), (ax + 2.4 * SS, ay + 1.0 * SS)], fill=cue_hi, width=int(1.0 * SS))

    out_hi = _apply_pz_sticker_outline(art, outline_px=2.2)
    out = downsample(out_hi, 64, 64)
    out.save(os.path.join(OUT, f"cd_blade_{kind}.png"))


def build_preview():
    """Write a full composite preview on a grassy background for quick review."""
    bg = Image.new("RGBA", (640, 210), (54, 62, 34, 255))
    dash = Image.open(os.path.join(OUT, "cd_hud_panel.png"))
    rpm = Image.open(os.path.join(OUT, "gauge_rpm.png"))
    spd = Image.open(os.path.join(OUT, "gauge_speed.png"))
    blade_raise = Image.open(os.path.join(OUT, "blade_raise.png"))
    blade_lower = Image.open(os.path.join(OUT, "blade_lower.png"))
    rocker = Image.open(os.path.join(OUT, "winch_rocker_off.png"))

    ox, oy = 30, 210 - DASH_H
    bg.paste(dash, (ox, oy), dash)
    bg.paste(rpm, (ox + 122, oy + 56), rpm)
    bg.paste(spd, (ox + 342, oy + 56), spd)
    bg.paste(blade_raise, (ox + 54, oy + 94), blade_raise)
    bg.paste(blade_lower, (ox + 54, oy + 94 + 30), blade_lower)
    bg.paste(rocker, (ox + 478, oy + 102), rocker)

    # Draw representative needles & placeholders for vanilla icons so composition is 100% clear
    d = ImageDraw.Draw(bg)
    # RPM needle (~1.0 x1000)
    r_cx, r_cy = ox + 122 + 58, oy + 56 + 58
    ang = math.radians(140 + 260 * 0.25)
    d.line([(r_cx, r_cy), (r_cx + 38 * math.cos(ang), r_cy + 38 * math.sin(ang))], fill=(235, 30, 30, 255), width=2)
    # Speed needle (~10 MPH)
    s_cx, s_cy = ox + 342 + 58, oy + 56 + 58
    ang2 = math.radians(140 + 260 * 0.25)
    d.line([(s_cx, s_cy), (s_cx + 38 * math.cos(ang2), s_cy + 38 * math.sin(ang2))], fill=(235, 30, 30, 255), width=2)
    # Vanilla fuel circle placeholder
    f_cx, f_cy = ox + 290, oy + 56
    d.ellipse([f_cx - 38, f_cy - 38, f_cx + 38, f_cy + 38], fill=(8, 8, 8, 255), outline=(195, 195, 195, 255), width=4)
    d.text((f_cx - 24, f_cy - 10), "E", fill=(230, 230, 230, 255))
    d.text((f_cx + 16, f_cy - 10), "F", fill=(230, 230, 230, 255))
    d.line([(f_cx, f_cy), (f_cx + 10, f_cy - 22)], fill=(235, 30, 30, 255), width=2)
    # Vanilla ignition placeholder
    i_cx, i_cy = ox + IGNITION_CENTER[0], oy + IGNITION_CENTER[1]
    d.ellipse([i_cx - 18, i_cy - 18, i_cx + 18, i_cy + 18], fill=(205, 205, 205, 255), outline=(70, 70, 70, 255), width=2)
    d.rounded_rectangle([i_cx - 9, i_cy - 4, i_cx + 9, i_cy + 4], radius=2, fill=(38, 38, 38, 255))
    # Gear label
    f_g = load_font(15, bold=True)
    draw_centered_text(d, ox + 87, oy + 69, "1", f_g, (240, 240, 240, 255))
    # Mock status icons
    d.rounded_rectangle([ox + 128, oy + 26, ox + 154, oy + 44], radius=3, fill=(35, 195, 55, 255))
    d.rounded_rectangle([ox + 166, oy + 26, ox + 192, oy + 44], radius=2, outline=(35, 195, 55, 255), width=2)
    d.ellipse([ox + 368, oy + 27, ox + 390, oy + 43], outline=(145, 145, 145, 255), width=2)
    d.polygon([(ox + 426, oy + 35), (ox + 438, oy + 26), (ox + 438, oy + 44)], fill=(35, 195, 55, 255))

    prev_path = os.path.join(MOD, ".tmp_hud_preview.png")
    bg.save(prev_path)

    # Also build a zoomed state strip for blade raise/lower + rockers
    strip = Image.new("RGBA", (380, 90), (24, 24, 24, 255))
    x = 12
    for fn in ("blade_raise.png", "blade_lower.png"):
        im = Image.open(os.path.join(OUT, fn))
        strip.paste(im, (x, 28), im)
        x += 58
    x += 12
    for fn in ("winch_rocker_off.png", "winch_rocker_ready.png", "winch_rocker_on.png"):
        im = Image.open(os.path.join(OUT, fn))
        strip.paste(im, (x, 18), im)
        x += 52
    strip_path = os.path.join(MOD, ".tmp_hud_states.png")
    strip.resize((strip.width * 2, strip.height * 2), Image.Resampling.NEAREST).save(strip_path)

    # Radial V-menu winch icons preview on PZ-like dark translucent-slate disc
    rstrip = Image.new("RGBA", (320, 96), (36, 40, 44, 255))
    rd = ImageDraw.Draw(rstrip)
    rx = 16
    for fn in (
        "cd_winch_hook_on.png",
        "cd_winch_hook_off.png",
        "cd_winch_reel_on.png",
        "cd_winch_reel_off.png",
    ):
        rd.ellipse([rx - 4, 12, rx + 68, 84], fill=(18, 20, 22, 230), outline=(72, 76, 82, 255), width=1)
        im = Image.open(os.path.join(OUT, fn))
        rstrip.paste(im, (rx, 16), im)
        rx += 74
    radial_path = os.path.join(MOD, ".tmp_winch_radial_preview.png")
    rstrip.resize((rstrip.width * 2, rstrip.height * 2), Image.Resampling.NEAREST).save(radial_path)

    # Radial V-menu blade icons preview (Raise / Lower ISO action stickers)
    bstrip = Image.new("RGBA", (180, 96), (36, 40, 44, 255))
    bd = ImageDraw.Draw(bstrip)
    bx = 16
    for fn in ("cd_blade_raise.png", "cd_blade_lower.png"):
        bd.ellipse([bx - 4, 12, bx + 68, 84], fill=(18, 20, 22, 230), outline=(72, 76, 82, 255), width=1)
        im = Image.open(os.path.join(OUT, fn))
        bstrip.paste(im, (bx, 16), im)
        bx += 74
    blade_radial_path = os.path.join(MOD, ".tmp_blade_radial_preview.png")
    bstrip.resize((bstrip.width * 2, bstrip.height * 2), Image.Resampling.NEAREST).save(blade_radial_path)
    return prev_path, strip_path, radial_path, blade_radial_path


def cleanup_obsolete():
    for fn in (
        "dashboard.png",
        "blade_up.png",
        "blade_ground.png",
        "blade_dig.png",
        "icon_blade_up.png",
        "icon_blade_ground.png",
        "icon_blade_dig.png",
        "winch_icon.png",
        "winch_icon_on.png",
        "winch_toggle.png",
        "winch_toggle_on.png",
    ):
        p = os.path.join(OUT, fn)
        if os.path.exists(p):
            os.remove(p)


def main():
    ensure_out()
    cleanup_obsolete()
    build_dashboard()
    build_gauges()
    build_blades()
    build_winch()
    build_winch_radial_icons()
    build_blade_radial_icons()
    prev, states, radial, blade_radial = build_preview()
    print(f"Wrote HUD textures to {OUT}")
    print(f"Preview: {prev}")
    print(f"States:  {states}")
    print(f"Radial:  {radial}")
    print(f"Blade:   {blade_radial}")


if __name__ == "__main__":
    main()
