#!/usr/bin/env python3
"""Build 4x-supersampled CrawlerDozer operator-dashboard textures.

Writes PNGs into Contents/mods/CrawlerDozer/42.20/media/ui/crawlerdozer/:
  dashboard.png              580x168  charcoal trapezoid + CAT-yellow edge trim
  gauge_rpm.png              116x106  260-deg round chrome dial (0-4 x1000 RPM)
  gauge_speed.png            116x106  260-deg round chrome dial (0-40 MPH)
  blade_up.png               52x60    side-profile moldboard + UP
  blade_ground.png           52x60    side-profile moldboard + GND
  blade_dig.png              52x60    side-profile moldboard + DIG
  winch_rocker_off.png       40x54    metallic rocker (unhooked) + REEL
  winch_rocker_ready.png     40x54    metallic rocker (hooked/ready) + REEL
  winch_rocker_on.png        40x54    illuminated green rocker (reeling) + REEL
"""
from __future__ import annotations

import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFont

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


def build_blade_tile(kind: str, label: str):
    """50x60 crisp white side-profile dozer blade + centered pose label."""
    W, H = 50 * SS, 60 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    white = (242, 242, 242, 255)
    dim = (145, 145, 145, 220)
    stroke = int(2.2 * SS)

    # Ground reference line at y = 32
    gy = 32 * SS
    if kind == "dig":
        # Ground line with a shallow cut notch in front of the digging edge
        d.line([(5 * SS, gy), (11 * SS, gy), (15 * SS, gy + 4 * SS), (22 * SS, gy + 4 * SS), (25 * SS, gy), (45 * SS, gy)], fill=dim, width=int(1.4 * SS))
    else:
        d.line([(5 * SS, gy), (45 * SS, gy)], fill=dim, width=int(1.4 * SS))

    if kind == "up":
        dy = -9.5 * SS
        pitch = -0.10
    elif kind == "ground":
        dy = 0.0
        pitch = 0.0
    else:  # dig
        dy = 4.0 * SS
        pitch = 0.20

    ox, oy = 16 * SS, gy + dy

    def rot(px, py):
        c, s = math.cos(pitch), math.sin(pitch)
        return (ox + px * c - py * s, oy + px * s + py * c)

    # Curved moldboard C-profile facing left
    blade_curve = [
        rot(-5 * SS, -16 * SS),
        rot(-1 * SS, -14 * SS),
        rot(1 * SS, -8 * SS),
        rot(0 * SS, -2 * SS),
        rot(-3 * SS, 0 * SS),
    ]
    d.line(blade_curve, fill=white, width=int(3.2 * SS), joint="curve")

    # Push beam + hydraulic lift strut extending right from back of blade
    beam_back = rot(24 * SS, -5 * SS)
    beam_low = rot(1 * SS, -3 * SS)
    beam_hi = rot(1 * SS, -12 * SS)
    strut_top = rot(19 * SS, -13.5 * SS)

    d.line([beam_low, beam_back], fill=white, width=stroke)
    d.line([beam_hi, strut_top], fill=white, width=int(1.8 * SS))
    tr = 2.4 * SS
    d.ellipse([beam_back[0] - tr, beam_back[1] - tr, beam_back[0] + tr, beam_back[1] + tr], fill=white)

    # Crisp centered pose label in lower band
    f = load_font(int(10.5 * SS), bold=True)
    draw_centered_text(d, W / 2, 48.5 * SS, label, f, white)

    out = downsample(img, 50, 60)
    out.save(os.path.join(OUT, f"blade_{kind}.png"))


def build_blades():
    build_blade_tile("up", "UP")
    build_blade_tile("ground", "GND")
    build_blade_tile("dig", "DIG")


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


def build_preview():
    """Write a full composite preview on a grassy background for quick review."""
    bg = Image.new("RGBA", (640, 210), (54, 62, 34, 255))
    dash = Image.open(os.path.join(OUT, "cd_hud_panel.png"))
    rpm = Image.open(os.path.join(OUT, "gauge_rpm.png"))
    spd = Image.open(os.path.join(OUT, "gauge_speed.png"))
    blade = Image.open(os.path.join(OUT, "blade_dig.png"))
    rocker = Image.open(os.path.join(OUT, "winch_rocker_off.png"))

    ox, oy = 30, 210 - DASH_H
    bg.paste(dash, (ox, oy), dash)
    bg.paste(rpm, (ox + 122, oy + 56), rpm)
    bg.paste(spd, (ox + 342, oy + 56), spd)
    bg.paste(blade, (ox + 54, oy + 94), blade)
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

    # Also build a zoomed state strip for blades + rockers
    strip = Image.new("RGBA", (380, 90), (24, 24, 24, 255))
    x = 12
    for fn in ("blade_up.png", "blade_ground.png", "blade_dig.png"):
        im = Image.open(os.path.join(OUT, fn))
        strip.paste(im, (x, 15), im)
        x += 62
    x += 12
    for fn in ("winch_rocker_off.png", "winch_rocker_ready.png", "winch_rocker_on.png"):
        im = Image.open(os.path.join(OUT, fn))
        strip.paste(im, (x, 18), im)
        x += 52
    strip_path = os.path.join(MOD, ".tmp_hud_states.png")
    strip.resize((strip.width * 2, strip.height * 2), Image.Resampling.NEAREST).save(strip_path)
    return prev_path, strip_path


def cleanup_obsolete():
    for fn in (
        "dashboard.png",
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
    prev, states = build_preview()
    print(f"Wrote HUD textures to {OUT}")
    print(f"Preview: {prev}")
    print(f"States:  {states}")


if __name__ == "__main__":
    main()
