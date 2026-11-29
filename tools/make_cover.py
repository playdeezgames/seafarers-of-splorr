#!/usr/bin/env python3
"""Draws the itch.io cover, assets/cover.png (630x500), from the game's own Bountiful Bits coast tiles and m6x11 font:
the open sea, two islands, the ship under sail, a wreck's red cross, and the title. Run: python3 -I tools/make_cover.py"""
import math
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sheet = Image.open(os.path.join(ROOT, 'assets/tiles/natural.png')).convert('RGBA')
font = Image.open(os.path.join(ROOT, 'assets/font/m6x11.png')).convert('RGBA')

W, H = 630, 500
SEA, FLECK, DEEP = (0x24, 0x50, 0x8a), (0x3a, 0x6a, 0xa8), (0x0e, 0x1a, 0x2e)
WHITE, GOLD, RED, DIM = (0xf4, 0xec, 0xd8), (0xf5, 0xc5, 0x42), (0xe0, 0x53, 0x3a), (0xa8, 0xb8, 0xd0)
T = 10  # tile size in the sheet
S = 4   # cover pixels per tile pixel

img = Image.new('RGBA', (W, H), SEA + (255,))
draw = ImageDraw.Draw(img)


def h(x, y):
    """The same tile hash as the web layer, so flecks and trees look like the game's."""
    v = (x * 73856093) ^ (y * 19349663)
    return abs(v) % 1000003


# Sea flecks, as in the sea view.
for ty in range(0, H // (T * 2) + 1):
    for tx in range(0, W // (T * 2) + 1):
        v = h(tx, ty)
        if v % 5 == 0:
            x, y = tx * T * 2 + (v // 5 % 7) * 2, ty * T * 2 + (v // 35 % 8) * 2
            draw.rectangle([x, y, x + 5, y + 1], fill=FLECK)


def coast_tile(mask, v):
    """The Bountiful Bits blob piece for a land tile's neighbours (1 north, 2 east, 4 south, 8 west)."""
    table = {6: (17, 11), 12: (18, 11), 3: (16, 14), 9: (20, 13), 7: (17, 12), 14: (19, 12), 11: (17, 14), 13: (19, 14)}
    if mask == 15:
        inner = [(18, 13), (17, 13), (19, 13), (18, 12), (18, 14)]
        return inner[v % 5]
    return table.get(mask, (14, 10))


def put_tile(col, row, x, y):
    t = sheet.crop((col * T, row * T, col * T + T, row * T + T)).resize((T * S, T * S), Image.NEAREST)
    img.alpha_composite(t, (x, y))


def island(blocks, ox, oy):
    """An island as the game builds them: 2 by 2 blocks of land, drawn with the coastline pieces."""
    land = set()
    for bx, by in blocks:
        for dy in range(2):
            for dx in range(2):
                land.add((bx + dx, by + dy))
    for (x, y) in land:
        m = (1 if (x, y - 1) in land else 0) | (2 if (x + 1, y) in land else 0) | (4 if (x, y + 1) in land else 0) | (8 if (x - 1, y) in land else 0)
        v = h(x + 50, y + 50)
        col, row = coast_tile(m, v)
        px, py = ox + x * T * S, oy + y * T * S
        put_tile(col, row, px, py)
        if m == 15 and v % 3 == 0:
            put_tile(22 + v // 3 % 6, 1, px, py)  # a tree


island([(0, 0), (1, 0), (1, 1), (2, 1)], -20, 300)
island([(0, 0), (0, 1), (1, 1)], 470, 250)


def ship(cx, cy, heading, scale):
    """The game's ship, a few polygons, turned to a heading."""
    a = math.radians(heading)

    def pt(x, y):
        return (cx + scale * (x * math.cos(a) - y * math.sin(a)), cy + scale * (x * math.sin(a) + y * math.cos(a)))

    shadow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).polygon([pt(0, -6), pt(4, -1), pt(3, 6), pt(-3, 6), pt(-4, -1)], fill=DEEP + (128,))
    img.alpha_composite(shadow)
    draw.polygon([pt(0, -7), pt(3, -2), pt(3, 5), pt(-3, 5), pt(-3, -2)], fill=(0x8a, 0x55, 0x20))
    draw.polygon([pt(-5, -1), pt(5, -1), pt(5, 1), pt(-5, 1)], fill=WHITE)
    draw.polygon([pt(-1, -1), pt(1, -1), pt(1, 1), pt(-1, 1)], fill=(0x5a, 0x34, 0x10))
    # The wake.
    for k in range(1, 5):
        x, y = pt(0, 6 + k * 4)
        draw.rectangle([x - 3, y - 1, x + 3, y + 1], fill=FLECK)


ship(330, 360, 60, 6)

# The wreck's red cross, as on the chart.
for d in range(-12, 13, 3):
    for x, y in ((470 + d, 430 + d), (470 + d, 430 - d)):
        draw.rectangle([x - 1, y - 1, x + 1, y + 1], fill=RED)

# The m6x11 font: 16 by 6 cells of 10 by 14 from ASCII 32, 11 rows above the baseline; proportional like the page.
advance = {}
for code in range(32, 127):
    i = code - 32
    cx, cy = (i % 16) * 10, (i // 16) * 14
    right = -1
    for y in range(14):
        for x in range(10):
            if font.getpixel((cx + x, cy + y))[3] > 0:
                right = max(right, x)
    advance[code] = 4 if right < 0 else right + 2


def text(s, y, scale, colour, shadow=True):
    width = sum(advance[ord(c)] for c in s) * scale
    x = (W - width) // 2
    for c in s:
        i = ord(c) - 32
        cx, cy = (i % 16) * 10, (i // 16) * 14
        for gy in range(14):
            for gx in range(10):
                if font.getpixel((cx + gx, cy + gy))[3] > 0:
                    px, py = x + gx * scale, y + gy * scale
                    if shadow:
                        draw.rectangle([px + scale // 2, py + scale // 2, px + scale // 2 + scale - 1, py + scale // 2 + scale - 1], fill=DEEP)
                    draw.rectangle([px, py, px + scale - 1, py + scale - 1], fill=colour)
        x += advance[ord(c)] * scale


text("SEAFARERS", 34, 8, GOLD)
text("of SPLORR!!", 150, 5, WHITE)
text("Sail, trade, dive for treasure, retire rich.", 228, 2, DIM)

img.convert('RGB').save(os.path.join(ROOT, 'assets/cover.png'))
print("assets/cover.png", img.size)
