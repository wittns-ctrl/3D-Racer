"""Finds the middle of the road of a downloaded circuit, all the way round. tools/build_circuits.py
uses it. Needs Python with numpy and Pillow.

It gets a few rough points in driving order. Between them it looks for the way over the road's
surface, moves that line to the middle, smooths it, and measures the heights.
"""
import heapq

import numpy as np
from PIL import Image, ImageDraw

from build_tracks import soften, spread

# How far around the road the map reaches, in metres.
ROOM = 70.0


def grow(mask, times=1):
    for _ in range(times):
        wide = mask.copy()
        wide[1:] |= mask[:-1]
        wide[:-1] |= mask[1:]
        wide[:, 1:] |= mask[:, :-1]
        wide[:, :-1] |= mask[:, 1:]
        mask = wide
    return mask


def draw(tris, low, size):
    picture = Image.new("1", (int(size[0]), int(size[1])))
    pen = ImageDraw.Draw(picture)
    for t in tris[..., :2] - low:
        pen.polygon([tuple(p) for p in t], fill=1)
    return np.asarray(picture).copy()


def find_way(cost, a, b):
    """The cheapest way between two points of the map."""
    tall, wide = cost.shape
    x0, x1 = max(min(a[0], b[0]) - 60, 0), min(max(a[0], b[0]) + 60, wide - 1)
    y0, y1 = max(min(a[1], b[1]) - 60, 0), min(max(a[1], b[1]) + 60, tall - 1)
    best, came, queue = {a: 0.0}, {}, [(0.0, a)]
    while queue:
        guess, c = heapq.heappop(queue)
        if c == b:
            break
        if guess > best[c] + np.hypot(c[0] - b[0], c[1] - b[1]) + 1e-6:
            continue
        for dx, dy, far in ((1, 0, 1), (-1, 0, 1), (0, 1, 1), (0, -1, 1), (1, 1, 1.414), (1, -1, 1.414), (-1, 1, 1.414), (-1, -1, 1.414)):
            n = (c[0] + dx, c[1] + dy)
            if x0 <= n[0] <= x1 and y0 <= n[1] <= y1:
                price = best[c] + far * cost[n[1], n[0]]
                if price < best.get(n, 1e18):
                    best[n], came[n] = price, c
                    heapq.heappush(queue, (price + ((n[0] - b[0]) ** 2 + (n[1] - b[1]) ** 2) ** 0.5, n))
    way = [b]
    while way[-1] != a:
        way.append(came[way[-1]])
    return way[::-1]


def sides(line):
    f = np.roll(line, -2, 0) - np.roll(line, 2, 0)
    f /= np.maximum(np.linalg.norm(f, axis=1), 1e-9)[:, None]
    return np.stack([f[:, 1], -f[:, 0]], -1)


def bend(line, trust, stiff=40.0):
    """Bends like a steel ruler, held in place where the middle of the road is certain."""
    n = len(line)
    k = np.zeros((n, n))
    i = np.arange(n)
    for shift, share in ((0, 6.0), (1, -4.0), (-1, -4.0), (2, 1.0), (-2, 1.0)):
        k[i, (i + shift) % n] = share * stiff
    k[i, i] += trust
    return np.linalg.solve(k, line * trust[:, None])


def trace(road, beside, points, walls=None, widest=22.0):
    """road and beside are triangles in metres: the road itself, and other ground a car can use.
    walls are triangles that the way must not cross. points are x and y in metres, in driving order. Returns the route, and the width of the road at
    each point of it."""
    points = np.array(points, float)
    low = points.min(0) - ROOM
    size = np.ceil(points.max(0) + ROOM - low)
    on_road = draw(road, low, size)
    on_side = draw(beside, low, size) if len(beside) else np.zeros_like(on_road)
    full = grow(on_road)
    wall = grow(draw(walls, low, size)) if walls is not None and len(walls) else np.zeros_like(on_road)
    on_road &= ~wall
    full &= ~wall
    # Deeper inside the road is better, so the way keeps to the middle.
    depth, left = np.zeros(full.shape), full
    for _ in range(9):
        depth += left
        left = ~grow(~left)
    cost = np.where(full, 1 + 6 * np.exp(-depth / 2.2), np.where(on_side, 14.0, 40.0))
    cost[wall] = 500.0
    spots = []
    for x, y in points - low:
        ys, xs = np.mgrid[max(0, int(y) - 14):int(y) + 15, max(0, int(x) - 14):int(x) + 15]
        value = np.hypot(xs - x, ys - y) - depth[ys, xs] * 1.2 + np.where(full[ys, xs], 0, 40)
        i = value.argmin()
        spots.append((int(xs.flat[i]), int(ys.flat[i])))
    way = []
    for a, b in zip(spots, spots[1:] + spots[:1]):
        way += find_way(cost, a, b)[:-1]
    line = soften(spread(np.array(way, float), 2.0), 6)
    reach = np.arange(0, 16, 0.5)
    for _ in range(5):
        side, ends = sides(line), []
        for sign in (1, -1):
            p = line[:, None] + sign * side[:, None] * reach[None, :, None]
            i = np.clip(p.round().astype(int), 0, [full.shape[1] - 1, full.shape[0] - 1])
            on = on_road[i[..., 1], i[..., 0]]
            on[:, :5] = True
            ends.append(np.where(on.all(1), 99.0, reach[np.argmin(on, 1)]))
        right, left_ = ends
        good = (right < 14) & (left_ < 14) & (right + left_ < widest)
        width = np.where(good, right + left_, np.nan)
        move = np.where(good, (right - left_) / 2, 0.0)
        # Where a pit lane or a run-off joins the road, its middle isn't the middle of the road.
        usual = np.nanmedian(width)
        move[~good | (width > usual * 1.35)] = 0.0
        line = spread(soften(line + side * np.clip(soften(move, 3), -2, 2)[:, None], 5), 2.0)
    # The middle counts less where the road is wide or its edges are unknown.
    width = np.nan_to_num(width, nan=usual * 2)
    trust = np.where(soften((np.abs(width - usual) > usual * 0.2).astype(float), 6) > 0.02, 0.004, 1.0)
    trust = np.interp(np.arange(len(line)) / len(line), np.arange(len(trust)) / len(trust), trust)
    line = spread(bend(line, trust), 2.0) + low
    width = np.interp(np.arange(len(line)) / len(line), np.arange(len(width)) / len(width), width)
    return np.c_[line, heights(np.concatenate([road, beside]) if len(beside) else road, line)], width


def heights(tris, line):
    """The height of the road under every point. It follows the same layer, so bridges work."""
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    tris = tris[np.abs(n[:, 2]) > 0.6 * np.maximum(np.linalg.norm(n, axis=1), 1e-12)]
    low, high = tris[..., :2].min(1), tris[..., :2].max(1)
    found = []
    for q in line:
        t = tris[((low <= q) & (high >= q)).all(1)]
        a, b, c = t[:, 0], t[:, 1], t[:, 2]
        with np.errstate(all="ignore"):
            d = (b[:, 1] - c[:, 1]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 1] - c[:, 1])
            u = ((b[:, 1] - c[:, 1]) * (q[0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (q[1] - c[:, 1])) / d
            v = ((c[:, 1] - a[:, 1]) * (q[0] - c[:, 0]) + (a[:, 0] - c[:, 0]) * (q[1] - c[:, 1])) / d
            inside = (u >= -0.001) & (v >= -0.001) & (u + v <= 1.001)
        found.append((u * a[:, 2] + v * b[:, 2] + (1 - u - v) * c[:, 2])[inside])
    start = next(i for i, z in enumerate(found) if len(z) and np.ptp(z) < 0.3)
    last, level = float(np.median(found[start])), np.full(len(line), np.nan)
    for k in range(len(line)):
        i = (start + k) % len(line)
        if len(found[i]):
            near = found[i][np.argmin(np.abs(found[i] - last))]
            if abs(near - last) < 1.5:
                last = level[i] = float(near)
    known = np.where(np.isfinite(level))[0]
    print(f"   heights found at {len(known)} of {len(line)} points")
    return soften(np.interp(np.arange(len(line)), known, level[known], period=len(line)), 3)
