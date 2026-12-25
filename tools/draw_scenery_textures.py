"""Draws the pictures for the scenery of the home circuit: leaves, needles, bark, plaster,
bricks, roof tiles and boards. Run it from the project folder with:

    python3 tools/draw_scenery_textures.py

It writes to assets/scenery/textures/. Needs Python with numpy and Pillow.
"""
import math
import os
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/scenery/textures")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(5)


def clouds(size, cells, layers=4):
    """Smooth random values from 0 to 1 that repeat at the edges."""
    total, weight, strength = np.zeros((size, size)), 0.0, 1.0
    for layer in range(layers):
        n = cells * 2 ** layer
        if n > size:
            break
        grid = rng.random((n, n))
        grid = np.pad(grid, ((0, 1), (0, 1)), mode="wrap")
        at = np.arange(size) * n / size
        i, f = at.astype(int), at % 1
        f = f * f * (3 - 2 * f)
        rows = grid[i] * (1 - f)[:, None] + grid[i + 1] * f[:, None]
        total += (rows[:, i] * (1 - f) + rows[:, i + 1] * f) * strength
        weight += strength
        strength *= 0.55
    return total / weight


def save(name, color):
    if color.ndim == 3 and color.shape[2] == 3:
        Image.fromarray((np.clip(color, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name))


def finish_leaves(picture, name, size):
    """Smaller, and with green behind the see-through parts, so no dark edges show."""
    small = picture.resize((size, size), Image.LANCZOS)
    a = np.asarray(small).astype(float) / 255
    alpha = a[..., 3]
    middle = (a[..., :3] * alpha[..., None]).sum((0, 1)) / alpha.sum()
    near = np.asarray(small.filter(ImageFilter.GaussianBlur(6))).astype(float) / 255
    fill = np.where(near[..., 3:] > 0.02, near[..., :3], middle)
    rgb = a[..., :3] * alpha[..., None] + fill * (1 - alpha[..., None])
    out = np.dstack([rgb, alpha])
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name))


def leaves(name, tint, count, length, width, seed):
    """A twig with many leaves."""
    r = random.Random(seed)
    n = 2048
    picture = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    draw = ImageDraw.Draw(picture)
    twigs = []
    for i in range(13):
        angle = math.radians(r.uniform(-105, 105))
        start = (n / 2 + r.uniform(-60, 60), n * 0.86 - r.uniform(0, n * 0.3))
        far = r.uniform(0.28, 0.5) * n
        end = (start[0] + math.sin(angle) * far, start[1] - math.cos(angle) * far * 0.9 - 40)
        draw.line([(n / 2, n * 0.97), start, end], fill=(58, 44, 30, 255), width=9)
        twigs.append((start, end))
    for i in range(count):
        a, b = r.choice(twigs)
        t = r.uniform(0.05, 1.05)
        x = a[0] + (b[0] - a[0]) * t + r.gauss(0, 42)
        y = a[1] + (b[1] - a[1]) * t + r.gauss(0, 42)
        turn = r.uniform(0, math.tau)
        long = length * r.uniform(0.7, 1.2)
        wide = width * r.uniform(0.7, 1.1)
        light = r.uniform(0.55, 1.2) * (0.72 + 0.4 * i / count)
        warm = r.uniform(-0.12, 0.2)
        color = tuple(int(max(0, min(255, c * light * k))) for c, k in zip(tint, (1 + warm, 1, 1 - warm)))
        side = []
        for k in range(13):
            u = k / 12
            side.append((u * long, wide * math.sin(math.pi * u ** 0.8) ** 0.9))
        outline = side + [(u, -v) for u, v in reversed(side)]
        c, s = math.cos(turn), math.sin(turn)
        place = lambda p: (x + p[0] * c - p[1] * s, y + p[0] * s + p[1] * c)
        draw.polygon([place(p) for p in outline], fill=color + (255,))
        # One half is a little darker, and the vein is light.
        dark = tuple(int(v * 0.8) for v in color)
        draw.polygon([place(p) for p in side] + [place((long, 0)), place((0, 0))], fill=dark + (255,))
        draw.line([place((0, 0)), place((long * 0.95, 0))], fill=tuple(min(255, int(v * 1.25)) for v in color) + (255,), width=4)
    finish_leaves(picture, name, 512)


def needles(name, tint, seed):
    r = random.Random(seed)
    n = 2048
    picture = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    draw = ImageDraw.Draw(picture)
    bars = [((n / 2, n * 0.99), (n / 2, n * 0.04))]
    for i in range(18):
        y = n * (0.93 - i * 0.048)
        long = n * 0.46 * (1 - (i / 19) ** 1.4) + 60
        side = 1 if i % 2 else -1
        bars.append(((n / 2, y), (n / 2 + side * long, y - long * 0.55)))
    for a, b in bars:
        far = math.dist(a, b)
        way = ((b[0] - a[0]) / far, (b[1] - a[1]) / far)
        draw.line([a, b], fill=(62, 46, 30, 255), width=10)
        for k in range(int(far / 5)):
            t = k * 5
            for side in (1, -1):
                angle = math.atan2(way[1], way[0]) + side * math.radians(r.uniform(28, 62))
                long = r.uniform(55, 95) * (1.1 - 0.5 * t / far)
                x, y = a[0] + way[0] * t, a[1] + way[1] * t
                light = r.uniform(0.55, 1.25)
                color = tuple(int(min(255, c * light)) for c in tint)
                draw.line([(x, y), (x + math.cos(angle) * long, y + math.sin(angle) * long)], fill=color + (255,), width=6)
    finish_leaves(picture, name, 512)


def bark():
    n = 512
    lines = clouds(n, 4)
    x = np.arange(n) / n
    ridges = np.abs(np.sin((x[None, :] * 11 + lines * 1.6) * math.pi * 2))
    crack = clouds(n, 32, 3)
    v = 0.35 + 0.5 * ridges ** 0.6 * (0.6 + 0.6 * crack)
    save("bark.jpg", np.dstack([v * 0.42, v * 0.33, v * 0.25]) * (0.8 + 0.4 * clouds(n, 3))[..., None])


def plaster():
    n = 512
    v = 0.86 + 0.09 * clouds(n, 3) + 0.07 * (rng.random((n, n)) - 0.5) + 0.05 * (clouds(n, 64, 2) - 0.5)
    save("plaster.jpg", np.dstack([v, v, v * 0.985]))


def bricks():
    n, rows, cols = 1024, 16, 8
    y, x = np.mgrid[0:n, 0:n] / n
    row = np.floor(y * rows)
    u = x * cols + 0.5 * (row % 2)
    col = np.floor(u) % cols
    gap = np.minimum(np.minimum(u % 1, 1 - u % 1) / cols, np.minimum((y * rows) % 1, 1 - (y * rows) % 1) / rows)
    tone = rng.random((rows, cols))[row.astype(int), col.astype(int)]
    rough = clouds(n, 40, 3)
    brick = np.dstack([0.52 + 0.2 * tone, 0.24 + 0.12 * tone, 0.17 + 0.07 * tone]) * (0.7 + 0.5 * rough)[..., None]
    mortar = np.dstack([0.6 + 0.1 * rough] * 3) * np.array([1, 0.96, 0.9])
    inside = np.clip((gap - 0.0035) / 0.002, 0, 1)[..., None]
    save("bricks.jpg", mortar * (1 - inside) + brick * inside)


def tiles():
    n, rows, cols = 1024, 12, 16
    y, x = np.mgrid[0:n, 0:n] / n
    v = (y * rows) % 1
    row = np.floor(y * rows).astype(int)
    u = (x * cols + 0.5 * (row % 2))
    col = np.floor(u).astype(int) % cols
    round_ = np.sin((u % 1) * math.pi) ** 0.5
    tone = rng.random((rows, cols))[row, col]
    shade = (0.35 + 0.65 * round_) * (0.55 + 0.45 * np.clip(v * 5, 0, 1)) * (0.75 + 0.5 * tone) * (0.8 + 0.4 * clouds(n, 20, 3))
    save("tiles.jpg", np.dstack([0.52 * shade, 0.235 * shade, 0.16 * shade]))


def concrete():
    n = 512
    v = 0.52 + 0.16 * (clouds(n, 3, 6) - 0.5) + 0.06 * (rng.random((n, n)) - 0.5)
    save("concrete.jpg", np.dstack([v, v * 0.985, v * 0.955]))


def boards():
    """Advertising for things that only exist in this game."""
    names = [("ASPHALT REDLINE", (190, 12, 14), (255, 255, 255)), ("REDLINE TYRES", (18, 18, 20), (250, 205, 30)),
             ("NORDVEX OIL", (12, 52, 120), (255, 255, 255)), ("LUMORIX ENERGY", (240, 240, 238), (10, 120, 70)),
             ("PADDOCK CAFE", (20, 95, 70), (250, 240, 215)), ("GRIPPAX BRAKES", (235, 115, 12), (20, 20, 22))]
    sheet = Image.new("RGB", (1024, 128 * len(names)))
    draw = ImageDraw.Draw(sheet)
    path = os.popen("fc-match -f '%{file}' 'sans:bold:italic'").read()
    for i, (text, back, front) in enumerate(names):
        draw.rectangle([0, i * 128, 1024, i * 128 + 128], fill=back)
        draw.rectangle([0, i * 128 + 116, 1024, i * 128 + 128], fill=front)
        size = 92
        font = ImageFont.truetype(path, size)
        while draw.textlength(text, font=font) > 940:
            size -= 2
            font = ImageFont.truetype(path, size)
        draw.text((512, i * 128 + 58), text, font=font, fill=front, anchor="mm")
    sheet.save(os.path.join(OUT, "boards.png"))


leaves("leaves_linden.png", (92, 124, 44), 620, 150, 56, 1)
leaves("leaves_birch.png", (122, 140, 52), 760, 104, 38, 2)
needles("needles.png", (58, 88, 46), 3)
bark(); plaster(); bricks(); tiles(); concrete(); boards()
