#!/usr/bin/env python3
"""Paint the crawler dozer textures onto the UV charts written by models/build_dozer.py.

Reads models/atlas.json and writes four PNGs into the mod's textures/Vehicles folder:
shell (colour), mask (damage / light zones), lights (lit lamp colours) and wheel.
Run build_dozer.py in Blender first whenever the mesh changes, then run this.
"""
import json
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
MOD = os.path.dirname(HERE)
OUT = os.path.join(MOD, "Contents", "mods", "CrawlerDozer", "42.20", "media", "textures", "Vehicles")
ATLAS = json.load(open(os.path.join(MOD, "models", "atlas.json")))

TEX = ATLAS["tex"]
D = ATLAS["density"]          # pixels per metre
SS = 3                        # supersampling factor
CHARTS = ATLAS["charts"]
random.seed(42)

YELLOW = (214, 166, 38)
YELLOW_DARK = (172, 130, 30)
YELLOW_LIGHT = (228, 188, 70)
BLACK = (26, 26, 26)
DARK = (46, 44, 41)
STEEL = (98, 96, 92)
STEEL_LIGHT = (136, 133, 126)
RUST = (100, 70, 48)
MUD = (92, 74, 54)

shell = Image.new("RGBA", (TEX * SS, TEX * SS), YELLOW_DARK + (255,))
draw = ImageDraw.Draw(shell)


class Chart:
    """Draws in chart metres: u to the right, v up, origin at the bottom-left corner."""

    def __init__(self, name):
        self.c = CHARTS[name]                      # x, y, pw, ph in pixels; w, h in metres
        swatch = self.c["kind"] == "swatch"
        self.width = self.c["pw"] / D if swatch else self.c["w"]
        self.height = self.c["ph"] / D if swatch else self.c["h"]

    def px(self, u, v):
        return ((self.c["x"] + u * D) * SS, (self.c["y"] + self.c["ph"] - v * D) * SS)

    def fill(self, color, bleed=2):
        x, y, w, h = self.c["x"], self.c["y"], self.c["pw"], self.c["ph"]
        draw.rectangle([(x - bleed) * SS, (y - bleed) * SS, (x + w + bleed) * SS - 1, (y + h + bleed) * SS - 1],
                       fill=color + (255,))

    def rect(self, u0, v0, u1, v1, fill=None, outline=None, width=0.01):
        a, b = self.px(u0, v1), self.px(u1, v0)
        draw.rectangle([a, b], fill=fill + (255,) if fill else None,
                       outline=outline + (255,) if outline else None, width=max(1, round(width * D * SS)))

    def poly(self, pts, fill):
        draw.polygon([self.px(u, v) for u, v in pts], fill=fill + (255,))

    def line(self, pts, fill, width=0.01):
        draw.line([self.px(u, v) for u, v in pts], fill=fill + (255,), width=max(1, round(width * D * SS)))

    def circle(self, u, v, r, fill=None, outline=None, width=0.01):
        a, b = self.px(u - r, v + r), self.px(u + r, v - r)
        draw.ellipse([a, b], fill=fill + (255,) if fill else None,
                     outline=outline + (255,) if outline else None, width=max(1, round(width * D * SS)))

    def dots(self, u0, v0, u1, v1, step, r, fill):
        v = v0 + step / 2
        row = 0
        while v < v1:
            u = u0 + step / 2 + (step / 2 if row % 2 else 0)
            while u < u1:
                self.circle(u, v, r, fill=fill)
                u += step
            v += step
            row += 1

    def text(self, u, v, s, height, fill):
        font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", round(height * D * SS))
        draw.text(self.px(u, v), s, font=font, fill=fill + (255,), anchor="lm")

    def shade(self, u0, v0, u1, v1, color, a_bottom, a_top):
        """Vertical gradient wash: alpha `a_bottom` at v0 fading to `a_top` at v1."""
        (x0, y0), (x1, y1) = self.px(u0, v1), self.px(u1, v0)
        x0, y0, x1, y1 = round(x0), round(y0), round(x1), round(y1)
        if x1 <= x0 or y1 <= y0:
            return
        grad = Image.linear_gradient("L").resize((x1 - x0, y1 - y0))      # black at top, white at bottom
        alpha = grad.point(lambda g: round(a_top + (a_bottom - a_top) * g / 255))
        shell.paste(Image.new("RGBA", (x1 - x0, y1 - y0), color + (255,)), (x0, y0), alpha)

    def streaks(self, count, color, alpha, length=(0.1, 0.5), width=0.012):
        layer = Image.new("RGBA", shell.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for _ in range(count):
            u = random.uniform(0, self.width)
            v = random.uniform(0, self.height)
            ln = random.uniform(*length)
            d.line([self.px(u, v), self.px(u + random.uniform(-0.02, 0.02), max(0, v - ln))],
                   fill=color + (alpha,), width=max(1, round(width * D * SS)))
        box = [round(c) for c in (*self.px(0, self.height), *self.px(self.width, 0))]
        shell.alpha_composite(layer.crop(box), (box[0], box[1]))


def bolts(ch, pts, r=0.012, fill=DARK):
    for u, v in pts:
        ch.circle(u, v, r, fill=fill)


# --- Flat colour swatches --------------------------------------------------------
for name, color in (("yellow", YELLOW), ("yellow_dark", YELLOW_DARK), ("black", BLACK),
                    ("dark", DARK), ("steel", STEEL)):
    Chart(name).fill(color)

# --- Track side: belt edge, sprocket, idlers, rollers, roller frame ---------------
T = ATLAS["track"]
ch = Chart("track_side")
ch.fill(DARK)
outer = [tuple(p) for p in T["outer"]]
inner = [tuple(p) for p in T["inner"]]
ch.poly(outer, (62, 59, 55))
ch.poly(inner, (20, 20, 20))
n = len(outer)
for i in range(n):                                  # track link joints across the belt edge
    p, q, pi, qi = outer[i], outer[(i + 1) % n], inner[i], inner[(i + 1) % n]
    links = max(1, round(math.dist(p, q) / 0.19))
    for k in range(links):
        f = (k + 0.5) / links
        ch.line([(p[0] + (q[0] - p[0]) * f, p[1] + (q[1] - p[1]) * f),
                 (pi[0] + (qi[0] - pi[0]) * f, pi[1] + (qi[1] - pi[1]) * f)], (28, 27, 26), 0.022)
y0 = T["y0"]
for k in range(7):                                  # seven track rollers
    u = -0.84 + 1.68 * k / 6 - y0
    ch.circle(u, 0.13, 0.085, fill=STEEL, outline=DARK)
    ch.circle(u, 0.13, 0.03, fill=DARK)
ch.rect(-0.95 - y0, 0.15, 0.95 - y0, 0.43, fill=YELLOW, outline=YELLOW_DARK, width=0.015)
ch.rect(-0.95 - y0, 0.15, 0.95 - y0, 0.20, fill=YELLOW_DARK)
bolts(ch, [(-0.8 + 0.4 * k - y0, 0.34) for k in range(5)], r=0.018)
for cy in (T["idler_y"], -T["idler_y"]):            # idlers with yellow hubs
    u, v = cy - y0, T["idler_z"]
    ch.circle(u, v, 0.265, fill=STEEL, outline=DARK, width=0.02)
    ch.circle(u, v, 0.20, fill=YELLOW, outline=YELLOW_DARK, width=0.02)
    ch.circle(u, v, 0.07, fill=DARK)
    bolts(ch, [(u + 0.13 * math.cos(a), v + 0.13 * math.sin(a)) for a in [math.pi * k / 3 for k in range(6)]])
u, v = T["sprocket"][0] - y0, T["sprocket"][1]      # elevated sprocket
for k in range(18):
    a = 2 * math.pi * k / 18
    ch.line([(u + 0.2 * math.cos(a), v + 0.2 * math.sin(a)), (u + 0.28 * math.cos(a), v + 0.28 * math.sin(a))],
            STEEL_LIGHT, 0.035)
ch.circle(u, v, 0.245, fill=STEEL, outline=DARK, width=0.015)
ch.circle(u, v, 0.22, fill=YELLOW, outline=YELLOW_DARK, width=0.02)
ch.circle(u, v, 0.08, fill=YELLOW_DARK, outline=DARK)
bolts(ch, [(u + 0.15 * math.cos(a), v + 0.15 * math.sin(a)) for a in [math.pi * k / 5 for k in range(10)]], r=0.014)
ch.shade(0, 0, ch.width, 0.45, MUD, 150, 0)

# --- Track belt: grouser bars along the shoe run ------------------------------------
ch = Chart("track_belt")
ch.fill((50, 48, 45))
pitch = T["perimeter"] / 39 * T["belt_u"]           # 39 shoes per side
for k in range(40):
    u = k * pitch
    ch.rect(u + pitch * 0.30, 0.02, u + pitch * 0.62, ch.height - 0.02, fill=(104, 101, 95))
    ch.rect(u, 0.0, u + pitch * 0.10, ch.height, fill=(24, 24, 23))
ch.rect(0, 0, ch.width, 0.025, fill=(34, 33, 32))
ch.rect(0, ch.height - 0.025, ch.width, ch.height, fill=(34, 33, 32))
ch.streaks(120, MUD, 120, length=(0.03, 0.15), width=0.03)

# --- Blade: rusty moldboard front, yellow ribbed back --------------------------------
ch = Chart("blade_front")
ch.fill(RUST)
ch.shade(0, 0, ch.width, ch.height * 0.55, (140, 122, 104), 170, 0)
ch.streaks(260, (64, 44, 30), 110, length=(0.15, 0.7), width=0.02)
ch.streaks(160, (150, 128, 104), 90, length=(0.1, 0.5), width=0.012)
ch.rect(0, ch.height - 0.07, ch.width, ch.height, fill=(74, 52, 36))
ch.rect(0, 0, ch.width, 0.11, fill=(84, 80, 76))
ch.line([(0, 0.11), (ch.width, 0.11)], (40, 36, 32), 0.012)
bolts(ch, [(0.12 + 0.22 * k, 0.055) for k in range(13)], r=0.016, fill=(44, 42, 40))
ch.rect(0, 0, 0.05, ch.height, fill=(74, 56, 42))
ch.rect(ch.width - 0.05, 0, ch.width, ch.height, fill=(74, 56, 42))

ch = Chart("blade_back")
ch.fill(YELLOW)
for v in (0.30, 0.72):
    ch.rect(0, v - 0.035, ch.width, v + 0.035, fill=YELLOW_DARK)
    ch.line([(0, v + 0.035), (ch.width, v + 0.035)], YELLOW_LIGHT, 0.01)
for u in (0.35, 1.05, 1.85, 2.55):
    ch.rect(u - 0.03, 0.1, u + 0.03, ch.height - 0.05, fill=YELLOW_DARK)
ch.rect(1.15, 0.25, 1.75, 0.85, fill=YELLOW_DARK, outline=DARK, width=0.012)
ch.rect(0, 0, ch.width, 0.09, fill=(84, 80, 76))
ch.streaks(50, RUST, 90, length=(0.1, 0.4), width=0.015)
ch.shade(0, 0, ch.width, 0.4, MUD, 120, 0)

# --- Hood, radiator guard, dash ----------------------------------------------------------
ch = Chart("hood_side")          # u = distance forward from the cowl, v = height above 0.95 m
ch.fill(YELLOW)
ch.rect(0.04, 0.09, ch.width - 0.04, ch.height - 0.14, outline=YELLOW_DARK, width=0.012)
ch.line([(0.62, 0.09), (0.62, ch.height - 0.14)], YELLOW_DARK, 0.012)
ch.rect(0.72, 0.16, 1.16, 0.46, fill=(96, 80, 34), outline=YELLOW_DARK, width=0.012)
ch.dots(0.74, 0.18, 1.14, 0.44, 0.045, 0.012, (40, 36, 24))
ch.rect(0.56, 0.24, 0.60, 0.32, fill=DARK)
ch.rect(0, ch.height - 0.13, ch.width, ch.height - 0.12, fill=YELLOW_DARK)
ch.streaks(40, RUST, 80, length=(0.05, 0.25))
ch.shade(0, 0, ch.width, 0.2, MUD, 90, 0)

ch = Chart("hood_top")           # u = across (0.42 m is the centreline), v = distance forward
ch.fill(YELLOW)
ch.rect(0, 0, 0.10, ch.height, fill=YELLOW_LIGHT)
ch.rect(ch.width - 0.10, 0, ch.width, ch.height, fill=YELLOW_LIGHT)
ch.line([(0.10, 0), (0.10, ch.height)], YELLOW_DARK, 0.01)
ch.line([(ch.width - 0.10, 0), (ch.width - 0.10, ch.height)], YELLOW_DARK, 0.01)
ch.line([(0.42, 0.05), (0.42, ch.height - 0.05)], YELLOW_DARK, 0.01)
ch.circle(0.27, 0.60, 0.085, fill=DARK, outline=BLACK)
ch.circle(0.59, 0.35, 0.12, fill=DARK, outline=BLACK)
ch.rect(0.14, 0.95, 0.70, 1.20, outline=YELLOW_DARK, width=0.01)
ch.streaks(30, RUST, 70, length=(0.05, 0.2))

ch = Chart("grill")              # black perforated radiator guard in a yellow frame
ch.fill(YELLOW)
ch.rect(0.07, 0.10, ch.width - 0.07, 0.80, fill=BLACK, outline=YELLOW_DARK, width=0.015)
ch.dots(0.08, 0.11, ch.width - 0.08, 0.79, 0.04, 0.009, (70, 68, 64))
ch.rect(0.07, 0.84, ch.width - 0.07, 0.95, fill=(54, 50, 44), outline=YELLOW_DARK, width=0.012)
bolts(ch, [(0.15 + 0.155 * k, 0.895) for k in range(5)], r=0.016, fill=(190, 186, 170))
ch.rect(0, 0, ch.width, 0.06, fill=YELLOW_DARK)
ch.shade(0, 0, ch.width, 0.3, MUD, 100, 0)

ch = Chart("dash")
ch.fill(YELLOW)
ch.rect(0.08, 0.26, ch.width - 0.08, 0.74, fill=DARK, outline=BLACK, width=0.015)
for k in range(4):
    u = 0.21 + 0.193 * k
    ch.circle(u, 0.55, 0.065, fill=(18, 18, 18), outline=(196, 192, 178), width=0.012)
    ch.line([(u, 0.55), (u + 0.04, 0.585)], (220, 80, 40), 0.01)
bolts(ch, [(0.2 + 0.15 * k, 0.36) for k in range(5)], r=0.02, fill=(150, 40, 30))
ch.rect(0.3, 0.02, 0.7, 0.2, fill=YELLOW_DARK)

# --- Consoles (machine sides beside the seat), tank rear, winch -------------------------------
for name in ("console_l", "console_r"):
    ch = Chart(name)
    ch.fill(YELLOW)
    ch.rect(0, 0.035, ch.width, 0.075, fill=BLACK)
    ch.rect(0.03, 0.10, ch.width - 0.03, ch.height - 0.03, outline=YELLOW_DARK, width=0.012)
    ch.text(0.50, 0.215, "D4H", 0.19, BLACK)
    ch.streaks(30, RUST, 80, length=(0.04, 0.15))

ch = Chart("rear")
ch.fill(YELLOW)
ch.rect(0.05, 0.05, ch.width - 0.05, ch.height - 0.05, outline=YELLOW_DARK, width=0.012)
ch.circle(0.78, 0.44, 0.06, fill=DARK, outline=BLACK)
ch.rect(0.14, 0.34, 0.50, 0.50, fill=BLACK)
ch.streaks(40, RUST, 90, length=(0.05, 0.25))
ch.shade(0, 0, ch.width, 0.2, MUD, 90, 0)

ch = Chart("winch")
ch.fill(DARK)
ch.rect(0.0, 0.0, 0.10, ch.height, fill=YELLOW_DARK)
ch.rect(ch.width - 0.10, 0.0, ch.width, ch.height, fill=YELLOW_DARK)
ch.rect(0.12, 0.10, ch.width - 0.12, 0.38, fill=STEEL)
v = 0.115
while v < 0.375:
    ch.line([(0.12, v), (ch.width - 0.12, v)], (60, 58, 55), 0.008)
    v += 0.026
ch.rect(0.26, 0.0, ch.width - 0.26, 0.07, fill=BLACK)

# --- ROPS: canopy roof, screens, work lamps -----------------------------------------------
ch = Chart("canopy_top")
ch.fill(YELLOW)
ch.rect(0.05, 0.05, ch.width - 0.05, ch.height - 0.05, outline=YELLOW_DARK, width=0.02)
for u in (0.67, 1.33):
    ch.line([(u, 0.08), (u, ch.height - 0.08)], YELLOW_DARK, 0.015)
ch.streaks(30, RUST, 55, length=(0.05, 0.25), width=0.02)

for name in ("screen", "screen_side"):
    ch = Chart(name)
    ch.fill((22, 22, 22))
    step = 0.075
    u = step / 2
    while u < ch.width:
        ch.line([(u, 0), (u, ch.height)], (86, 84, 78), 0.012)
        u += step
    v = step / 2
    while v < ch.height:
        ch.line([(0, v), (ch.width, v)], (86, 84, 78), 0.012)
        v += step
    ch.rect(0, 0, ch.width, ch.height, outline=(40, 40, 38), width=0.04)

LAMPS = {"lamp_fl": (222, 218, 196), "lamp_fr": (222, 218, 196), "lamp_rl": (150, 38, 30), "lamp_rr": (150, 38, 30)}
for name, lens in LAMPS.items():
    ch = Chart(name)
    ch.fill(BLACK)
    ch.rect(0.02, 0.02, ch.width - 0.02, ch.height - 0.02, fill=lens)

# --- Weathering: fine grain plus soft blotches over the whole sheet ----------------------------
shell = shell.resize((TEX, TEX), Image.LANCZOS)
fine = Image.effect_noise((TEX, TEX), 8).point(lambda g: max(0, min(255, 240 + (g - 128))))
coarse = Image.effect_noise((TEX // 16, TEX // 16), 40).resize((TEX, TEX), Image.BICUBIC)
coarse = coarse.filter(ImageFilter.GaussianBlur(3)).point(lambda g: max(0, min(255, 244 + (g - 128) // 5)))
grain = ImageChops.multiply(fine, coarse)
rgb = ImageChops.multiply(shell.convert("RGB"), Image.merge("RGB", (grain, grain, grain)))
shell = Image.merge("RGBA", (*rgb.split(), Image.new("L", (TEX, TEX), 255)))   # opaque = factory paint, no tint
shell.save(os.path.join(OUT, "vehicle_crawlerdozer_shell.png"))


def chart_box(name, grow=2):
    c = CHARTS[name]
    return [c["x"] - grow, c["y"] - grow, c["x"] + c["pw"] + grow - 1, c["y"] + c["ph"] + grow - 1]


# --- Mask: zone colours from vehicle_common.frag.h -----------------------------------------------
# Head = radiator guard (front-end damage), Hood = engine hood (greys out when the hood is removed),
# Tail = tank rear and winch, plus one zone per lamp. Everything else stays in the default zone.
mask = Image.new("RGBA", (TEX, TEX), (0, 0, 0, 255))
md = ImageDraw.Draw(mask)
ZONES = {
    "grill": (255, 0, 0), "hood_side": (255, 0, 127), "hood_top": (255, 0, 127),
    "rear": (0, 255, 0), "winch": (0, 255, 0),
    "lamp_fl": (191, 0, 0), "lamp_fr": (64, 0, 0), "lamp_rl": (0, 64, 0), "lamp_rr": (0, 191, 0),
}
for name, color in ZONES.items():
    md.rectangle(chart_box(name), fill=color + (255,))
mask.save(os.path.join(OUT, "vehicle_crawlerdozer_mask.png"))

# --- Lights: colour shown on each lamp while it is switched on -------------------------------------
lights = Image.new("RGBA", (TEX, TEX), (0, 0, 0, 0))
ld = ImageDraw.Draw(lights)
for name in LAMPS:
    lit = (255, 250, 220, 255) if name.startswith("lamp_f") else (255, 36, 20, 255)
    ld.rectangle(chart_box(name, grow=0), fill=lit)
lights.save(os.path.join(OUT, "vehicle_crawlerdozer_lights.png"))

# --- Wheel: the hidden roller that stands in for the game wheel ---------------------------------------
Image.new("RGBA", (64, 64), (58, 56, 53, 255)).save(os.path.join(OUT, "vehicle_crawlerdozer_wheel.png"))

print("painted shell, mask, lights, wheel at %d px/m into %s" % (D, OUT))
