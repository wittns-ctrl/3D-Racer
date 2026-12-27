"""Finds where the red and white barriers of the big tracks stand. Needs Python with numpy and Pillow.

    python3 -I tools/build_barriers.py monaco suzuka

It feels its way out from the middle of the road to both sides, until a wall, a rail, a bank or a
drop, and stops there. It writes resources/tracks/barriers/<name>.tres: the two lines, and the small
things that stand in the way, which track_import.gd leaves out of the model. After changing a track
or a route, run it again, import, and run tools/place_people.gd.

Motor City isn't one of them: tools/build_tracks.py builds its barriers into the model.
"""
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

from build_tracks import KINDS, ROOT, SIZES, around, dots, loose_parts, read_route, rights

# The barrier is at most this far from the middle of the road. Gravel and grass stay in front of it.
FURTHEST = 15.0
# Never nearer than this, so that two cars fit side by side.
NEAREST = 3.0
ROOM = FURTHEST + 4.0
BIN = 0.5
# Things that reach between these heights above the ground stop a car.
LOW, HIGH = 0.2, 1.4
# The ground may rise or fall this much in half a metre, and this much altogether.
STEP, SLOPE = 0.4, 2.5
# Shorter things than this, and low walls up to LONG, can be taken away.
SMALL, LONG = 6.0, 25.0
# But only if they make the street narrow for less than this many points of 2 m.
DIP = 9
# Things to drive through, so not even seen as something in the way.
SOFT = ("groove", "skid", "SKID", "SNOW_ON_ROAD")


def read_parts(name):
    """Kind, material and triangles of every surface. z is up."""
    folder = f"{ROOT}/assets/tracks/{name}"
    g = json.load(open(f"{folder}/{name}.gltf"))
    data = [open(f"{folder}/{b['uri']}", "rb").read() for b in g["buffers"]]

    def get(number):
        a = g["accessors"][number]
        v = g["bufferViews"][a["bufferView"]]
        n, kind = SIZES[a["type"]], np.dtype(KINDS[a["componentType"]])
        start, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0) or kind.itemsize * n
        raw = np.frombuffer(data[v["buffer"]], np.uint8)[start:]
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], kind.itemsize * n), (step, 1))
        return rows.copy().view(kind).reshape(-1, n)

    for node in g["nodes"]:
        if "mesh" not in node:
            continue
        for p in g["meshes"][node["mesh"]]["primitives"]:
            spots = get(p["attributes"]["POSITION"])[get(p["indices"]).ravel()] + np.array(node.get("translation", [0, 0, 0]), float)
            spots = np.stack([spots[:, 0], -spots[:, 2], spots[:, 1]], -1)
            yield node["name"].split("_")[0], g["materials"][p["material"]].get("name", ""), spots.reshape(-1, 3, 3)


class Street:
    """Looks up quickly where something is, seen from the route."""
    CELL = 0.4

    def __init__(self, route):
        self.route, self.side = route, rights(route)
        self.start = route[:, :2].min(0) - ROOM - 2.0
        size = np.ceil((np.ptp(route[:, :2], axis=0) + 2 * ROOM + 4.0) / self.CELL).astype(int) + 1
        # Where the track crosses itself on a bridge, both roads need a look-up of their own.
        self.layers = [(np.full(size, -1, np.int32), np.full(size, ROOM, np.float32)) for _ in range(2)]
        n = int(ROOM / self.CELL)
        for i, spot in enumerate(route):
            x, y = ((spot[:2] - self.start) / self.CELL).astype(int)
            part = np.s_[x - n:x + n + 1, y - n:y + n + 1]
            cx = (np.arange(x - n, x + n + 1) + 0.5) * self.CELL + self.start[0] - spot[0]
            cy = (np.arange(y - n, y + n + 1) + 0.5) * self.CELL + self.start[1] - spot[1]
            d = np.hypot(cx[:, None], cy[None]).astype(np.float32)
            nearest, far = self.layers[self.floor(i)]
            closer = d < far[part]
            far[part][closer] = d[closer]
            nearest[part][closer] = i

    def floor(self, i):
        """1 where the road is a bridge over another part of the route."""
        if not hasattr(self, "floors"):
            r = self.route
            self.floors = np.zeros(len(r), int)
            for k in range(len(r)):
                d = np.hypot(r[:, 0] - r[k, 0], r[:, 1] - r[k, 1])
                self.floors[k] = ((d < 2 * ROOM) & (r[k, 2] - r[:, 2] > 3.5)).any()
        return self.floors[i]

    def find(self, spots):
        """Which spots are near, the nearest point of the route, how far to its right, and how
        high above it."""
        c = np.floor((spots[:, :2] - self.start) / self.CELL).astype(int)
        inside = np.where(((c >= 0) & (c < self.layers[0][0].shape)).all(1))[0]
        out = []
        for nearest, _ in self.layers:
            i = nearest[tuple(c[inside].T)]
            which, i = inside[i >= 0], i[i >= 0]
            away = spots[which] - self.route[i]
            near = (np.abs(away[:, 2]) < 6.0) & (np.abs((away[:, :2] * self.side[i][:, ::-1] * [-1, 1]).sum(1)) < 3.0)
            out.append((which[near], i[near], (away[:, :2] * self.side[i]).sum(1)[near], away[near, 2]))
        return tuple(np.concatenate(x) for x in zip(*out))


def soft_dots(street, tris, gap):
    low, high = tris.min(1), tris.max(1)
    r = street.route
    use = ((high[:, :2] > r[:, :2].min(0) - ROOM) & (low[:, :2] < r[:, :2].max(0) + ROOM)).all(1)
    # Only pieces near the road: big circuits have far more scenery than that.
    c = np.clip(((low + high)[:, :2] / 2 - street.start) / Street.CELL, 0, np.array(street.layers[0][0].shape) - 1).astype(int)
    near = np.maximum(*(x[0][tuple(c.T)] for x in street.layers)) >= 0
    # Bigger ones count when the box around them has a place near the road in it.
    if not hasattr(street, "places"):
        some = (street.layers[0][0] >= 0) | (street.layers[1][0] >= 0)
        street.places = np.pad(some.astype(np.int64).cumsum(0).cumsum(1), ((1, 0), (1, 0)))
    shape = np.array(street.layers[0][0].shape)
    a = np.clip(np.floor((low[:, :2] - street.start) / Street.CELL), 0, shape).astype(int)
    b = np.clip(np.floor((high[:, :2] - street.start) / Street.CELL) + 1, 0, shape).astype(int)
    count = street.places[b[:, 0], b[:, 1]] - street.places[a[:, 0], b[:, 1]] - street.places[b[:, 0], a[:, 1]] + street.places[a[:, 0], a[:, 1]]
    wide = (high - low)[:, :2].max(1)
    return np.where(use & (near | ((wide > 6.0) & (count > 0))))[0]


def points(street, tris, number, gap=0.35):
    """Points all over these triangles, seen from the street, with the number of their triangle."""
    use = soft_dots(street, tris, gap)
    out = []
    for start in range(0, len(use), 40000):
        some = use[start:start + 40000]
        t = tris[some]
        long = np.linalg.norm(t - np.roll(t, 1, 1), axis=2).max(1)
        for n in np.unique(np.ceil(np.minimum(long, 700.0) / gap).astype(int)):
            pick = np.ceil(np.minimum(long, 700.0) / gap).astype(int) == n
            i, j = np.meshgrid(np.arange(n + 1), np.arange(n + 1))
            w = np.stack([i.ravel(), j.ravel()], -1)
            w = w[w.sum(1) <= n] / max(n, 1)
            w = np.c_[w, 1 - w.sum(1)]
            for a in range(0, pick.sum(), max(1, 2000000 // len(w))):
                block = np.where(pick)[0][a:a + max(1, 2000000 // len(w))]
                p = np.einsum("ijk,lj->ilk", t[block], w).reshape(-1, 3)
                owner = np.repeat(number[some[block]], len(w))
                which, i_, aside, up = street.find(p)
                out.append((owner[which], i_, aside, up))
    return tuple(np.concatenate(x) for x in zip(*out)) if out else tuple(np.zeros(0) for _ in range(4))


def build(name):
    route = read_route(name)
    street = Street(route)
    flat, things, low, high, info, total = [], [], [], [], [], 0
    for kind, material, tris in read_parts(name):
        if kind == "Decal" or material.startswith(SOFT):
            continue
        if kind in ("Road", "Ground"):
            flat.append(tris)
            continue
        group = loose_parts(tris)
        a, b = np.full((group.max() + 1, 3), 1e9), np.full((group.max() + 1, 3), -1e9)
        np.minimum.at(a, group, tris.min(1))
        np.maximum.at(b, group, tris.max(1))
        things.append((tris, group + total))
        low.append(a), high.append(b)
        info += [(kind, material)] * len(a)
        total += len(a)
    low, high = np.concatenate(low), np.concatenate(high)
    size = high - low
    wide = size[:, :2].max(1)
    small = (wide < SMALL) | ((wide < LONG) & (size[:, 2] < 1.3))
    bins, n = int(FURTHEST / BIN) + 3, len(route)
    flat = np.concatenate(flat)
    _, i, aside, up = points(street, flat, np.zeros(len(flat), int))
    tris, owner = np.concatenate([t[0] for t in things]), np.concatenate([t[1] for t in things])
    who, wi, waside, wup = points(street, tris, owner)
    edges, grounds, gone = [], [], np.zeros(total, bool)
    reach = []
    for way in (-1, 1):
        # The height of the ground at every distance from the middle.
        ground = np.full((n, bins), -np.inf)
        use = (aside * way > -0.3) & (np.abs(up) < 3.5)
        cell = i[use], np.clip((aside[use] * way / BIN).astype(int), 0, bins - 1)
        np.maximum.at(ground, cell, up[use])
        # A roof or a sign over the road is no wall: a car fits under it.
        lowest, walled = np.full((n, bins), np.inf), np.zeros((n, bins), bool)
        # What lies deep under the road doesn't count.
        near = up[use] > -1.0
        np.minimum.at(lowest, tuple(c[near] for c in cell), up[use][near])
        above = up[use] - lowest[cell]
        walled[tuple(c[(above > 0.3) & (above < 1.7)] for c in cell)] = True
        roofed = np.isfinite(ground) & (ground - np.minimum(lowest, ground) > 1.8) & ~walled
        ground[roofed] = lowest[roofed]
        for _ in range(2):
            holes = ~np.isfinite(ground)
            ground[holes] = np.maximum(np.roll(ground, 1, 0), np.roll(ground, -1, 0))[holes]
        # A crack between two pieces of ground is no edge: a car drives over it.
        before, after = ground[:, :-2], ground[:, 2:]
        with np.errstate(invalid="ignore"):
            crack = np.isfinite(ground[:, 1:-1]) & (ground[:, 1:-1] < before - STEP) & (np.abs(after - before) < 0.2)
        ground[:, 1:-1][crack] = before[crack]
        with np.errstate(invalid="ignore"):
            rise = np.abs(np.diff(ground, axis=1))
        stop = ~np.isfinite(ground)
        stop[:, 1:] |= ~(rise < STEP)
        with np.errstate(invalid="ignore"):
            stop |= ~(np.abs(ground - ground[:, :1]) < SLOPE)
        stop[:, :int(2.0 / BIN)] = False
        land = np.where(stop.any(1), stop.argmax(1) * BIN - BIN / 2, 99.0)
        # Beyond this, another part of the track is nearer.
        seen = np.zeros((n, bins), bool)
        seen[i[use], np.clip((aside[use] * way / BIN).astype(int), 0, bins - 1)] = True
        level = np.where(np.isfinite(ground), ground, 0.0)
        mine = waside * way > 0
        k, b = wi[mine], np.clip((waside[mine] * way / BIN).astype(int), 0, bins - 1)
        tall = wup[mine] - level[k, b]
        hits = (tall > LOW) & (tall < HIGH)
        k, far, by = k[hits], waside[mine][hits] * way, who[mine][hits]
        first, clear = land.copy(), land.copy()
        np.minimum.at(first, k, far)
        np.minimum.at(clear, k[~small[by]], far[~small[by]])
        first, clear = np.minimum(first, FURTHEST), np.minimum(clear, FURTHEST)
        # Small things that only make a short dip in the line are taken away.
        dip = clear - first > 0.8
        free = first.copy()
        if not dip.all():
            turn = int(np.where(~dip)[0][0])
            line = np.roll(dip, -turn)
            a = 0
            while a < n:
                if line[a]:
                    e = a
                    while e < n and line[e]:
                        e += 1
                    if e - a <= DIP or first[(a + turn) % n] < NEAREST:
                        at = (np.arange(a, e) + turn) % n
                        free[at] = clear[at]
                    a = e
                a += 1
        taken = small[by] & (far < free[k] - 0.01)
        gone[by[taken]] = True
        edge = np.minimum(free - 0.12, FURTHEST)
        for _ in range(2):
            edge = around(edge, 2, np.min)
        for _ in range(80):
            edge = np.minimum(free - 0.12, (np.roll(edge, 1) + 2 * edge + np.roll(edge, -1)) / 4)
        edge = np.maximum(edge, NEAREST)
        edges.append(edge)
        grounds.append(level)
        reach.append(first)
    # Decoration that reaches over the barrier, such as cones, signs and trees.
    for way, edge, level in zip((-1, 1), edges, grounds):
        mine = waside * way > 0
        k, far, by = wi[mine], waside[mine] * way, who[mine]
        tall = wup[mine] - level[k, np.clip((far / BIN).astype(int), 0, bins - 1)]
        taken = small[by] & (far < edge[k] + 0.1) & (tall > 0.12) & (tall < 2.6)
        solid = np.array([info[x][0] == "Solid" for x in range(total)])
        gone[by[taken & ~solid[by]]] = True
    # What stands on or hangs from these goes with them, like the crown of a tree.
    posts = np.where(gone & (size[:, 2] > 1.0) & (wide < 3.0))[0]
    for x in np.where(small & ~gone & (size.max(1) < 9.0))[0]:
        room = size[x, :2] * 0.2
        on = ((low[posts, :2] < high[x, :2] - room) & (high[posts, :2] > low[x, :2] + room)).all(1) \
            & (low[posts, 2] < low[x, 2] - 0.5) & (high[posts, 2] > low[x, 2] - 0.5)
        gone[x] = on.any()
    names = {}
    for x in np.where(gone)[0]:
        names[info[x]] = names.get(info[x], 0) + 1
    print(f"{name}: " + ", ".join(f"{e.min():.1f} to {e.max():.1f} m (usually {np.median(e):.1f}, narrowest at {2 * e.argmin()})" for e in edges))
    print("   nothing solid within reach:", *(int((r >= FURTHEST).mean() * 100) for r in reach), "%, taken away:", int(gone.sum()), sorted(names.items(), key=lambda e: -e[1])[:12])
    write(name, route, street.side, edges, grounds, [(info[x][1], low[x], high[x]) for x in np.where(gone)[0]])


def write(name, route, side, edges, grounds, boxes):
    os.makedirs(f"{ROOT}/resources/tracks/barriers", exist_ok=True)
    rows = []
    for way, edge, level in zip((-1, 1), edges, grounds):
        height = level[np.arange(len(edge)), np.clip((edge / BIN).astype(int) - 1, 0, None)]
        for _ in range(3):
            height = (np.roll(height, 1) + 2 * height + np.roll(height, -1)) / 4
        spots = np.c_[route[:, :2] + side * (way * edge)[:, None], route[:, 2] + height]
        rows.append(", ".join(f"{v:.2f}" for p in spots for v in (p[0], p[2], -p[1])))
    places = ", ".join(f"{v:.3f}" for _, a, b in boxes for v in (a[0], a[2], -b[1], b[0], b[2], -a[1]))
    with open(f"{ROOT}/resources/tracks/barriers/{name}.tres", "w") as f:
        f.write('[gd_resource type="Resource" script_class="BarrierPlan" format=3]\n\n'
                '[ext_resource type="Script" path="res://scripts/barrier_plan.gd" id="1"]\n\n[resource]\nscript = ExtResource("1")\n'
                f"left = PackedVector3Array({rows[0]})\nright = PackedVector3Array({rows[1]})\n"
                f"taken_places = PackedVector3Array({places})\n"
                f"taken_materials = PackedStringArray({', '.join(json.dumps(m) for m, _, _ in boxes)})\n")


if __name__ == "__main__":
    for track in sys.argv[1:]:
        build(track)
