"""Bends the hand in tools/driver_hand.json around the rim of a steering wheel, for tools/build_driver.py.
Each finger closes until all three of its parts touch the rim. The rim runs along Y through
the origin: X = away from the middle of the wheel, Z = to the driver. In metres."""

import json
import math
import numpy as np

RIM = 0.0155
# From the size of the model to a man's hand in metres.
SCALE = 0.11
# How far the hand leans, so the rim runs across the palm, in degrees.
PITCH = 16


def rot(axis, deg):
    """A turn around an axis."""
    a = np.array(axis, float)
    a /= np.linalg.norm(a)
    t = math.radians(deg)
    x, y, z = a
    c, s = math.cos(t), math.sin(t)
    C = 1 - c
    return np.array(
        [
            [c + x * x * C, x * y * C - z * s, x * z * C + y * s],
            [y * x * C + z * s, c + y * y * C, y * z * C - x * s],
            [z * x * C - y * s, z * y * C + x * s, c + z * z * C],
        ]
    )


def about(p, r):
    """A turn around a point."""
    m = np.eye(4)
    m[:3, :3] = r
    m[:3, 3] = p - r @ p
    return m


def arc(a, b):
    """The shortest turn from one direction to another."""
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    c = np.cross(a, b)
    s = np.linalg.norm(c)
    return np.eye(3) if s < 1e-8 else rot(c, math.degrees(math.atan2(s, a @ b)))


def quat(m):
    """The same turn as four numbers (w, x, y, z)."""
    K = (
        np.array(
            [
                [m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0],
                [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0],
                [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0],
                [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], m[0, 0] + m[1, 1] + m[2, 2]],
            ]
        )
        / 3
    )
    v, e = np.linalg.eigh(K)
    q = e[:, -1]
    q = np.array([q[3], q[0], q[1], q[2]])
    return q if q[0] >= 0 else -q


def qmul(a, b):
    aw, ax, ay, az = np.moveaxis(a, -1, 0)
    bw, bx, by, bz = np.moveaxis(b, -1, 0)
    return np.stack(
        [
            aw * bw - ax * bx - ay * by - az * bz,
            aw * bx + ax * bw + ay * bz - az * by,
            aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw,
        ],
        -1,
    )


class Hand:
    """The hand and its bones. turn holds how far each bone is bent."""

    def __init__(s, path):
        d = json.load(open(path))
        s.faces = d["faces"]
        P = np.array(d["points"])
        B = {b: np.array(v) for b, v in d["bones"].items()}
        o = B["wrist"][0]
        way = (B["finger3-1"][0] + B["finger4-1"][0]) / 2 - o
        way /= np.linalg.norm(way)
        k = B["finger2-1"][0] - B["finger5-1"][0]
        k -= way * (k @ way)
        k /= np.linalg.norm(k)
        x = np.cross(way, k)
        M = np.array([x, k, -way])  # rows: arm X (back of the hand), Y (to the index), Z (to the driver)
        s.rest = (P - o) @ M.T * SCALE
        s.b = {b: (v - o) @ M.T * SCALE for b, v in B.items()}
        s.names = ["arm"] + list(B)
        s.w = np.zeros((len(P), len(s.names)))
        for i, ws in enumerate(d["weights"]):
            for b, v in ws.items():
                s.w[i, s.names.index(b)] = v
        s.parent = {"wrist": "arm"}
        for i in range(1, 5):
            s.parent[f"metacarpal{i}"] = "wrist"
        for f in range(1, 6):
            s.parent[f"finger{f}-1"] = "wrist" if f == 1 else f"metacarpal{f - 1}"
            s.parent[f"finger{f}-2"] = f"finger{f}-1"
            s.parent[f"finger{f}-3"] = f"finger{f}-2"
        s.turn = {}
        s.place = np.eye(4)
        s.arm_turn = np.eye(3)

    def globals(s):
        G = {"arm": s.place}
        for b in s.names[1:]:
            G[b] = G[s.parent[b]] @ about(s.b[b][0], s.turn.get(b, np.eye(3)))
        G["arm"] = about((G["wrist"] @ np.r_[s.b["wrist"][0], 1])[:3], s.arm_turn) @ s.place
        return G

    def joints(s):
        G = s.globals()
        f = lambda b, i: G[b][:3, :3] @ s.b[b][i] + G[b][:3, 3]
        return {b: (f(b, 0), f(b, 1)) for b in s.b}

    def skin(s, pts=None, w=None):
        G = s.globals()
        pts = s.rest if pts is None else pts
        w = s.w if w is None else w
        q = np.array([quat(G[n][:3, :3]) for n in s.names])
        t = np.array([np.r_[0, G[n][:3, 3]] for n in s.names])
        d = 0.5 * qmul(t, q)
        big = q[np.argmax(w, 1)]
        sg = np.sign(np.einsum("ij,kj->ik", big, q))
        sg[sg == 0] = 1
        ww = w * sg
        r = ww @ q
        e = ww @ d
        n = np.linalg.norm(r, axis=1, keepdims=True)
        r /= n
        e /= n
        c = r * [1, -1, -1, -1]
        p = np.c_[np.zeros(len(pts)), pts]
        return qmul(qmul(r, p), c)[:, 1:] + 2 * qmul(e, c)[:, 1:]


# How far the knuckles are behind the middle of the rim, and how far the hand is turned.
PLACE = (0.003, -2.0)


def grip(path, thick=0.0012, r=RIM):
    h = Hand(path)
    far = lambda p: np.hypot(p[:, 0], p[:, 2])
    own = np.argmax(h.w, 1)
    idx = lambda *b: np.isin(own, [h.names.index(x) for x in b])
    base = rot([1, 0, 0], PITCH) @ rot([0, 1, 0], PLACE[1])
    lay = {}
    for f, fan in ((2, 1.5), (3, 0), (4, -1), (5, -3)):
        q, e = h.b[f"finger{f}-1"]
        v = e - q
        lay[f] = rot([1, 0, 0], math.degrees(math.atan2(v[1], -v[2])) * -1 + fan)
    palm = idx("metacarpal1", "metacarpal2", "metacarpal3", "metacarpal4", "finger2-1", "finger3-1", "finger4-1")
    m = np.eye(4)
    m[:3, :3] = base
    mc = base @ ((h.b["finger2-1"][0] + h.b["finger4-1"][0]) / 2)
    flex = np.array([0, 1.0, 0])
    want = np.array([52.0, 62, 36])

    def bend(f, t):
        for j in (1, 2, 3):
            h.turn[f"finger{f}-{j}"] = rot(flex, t[j - 1]) @ (lay[f] if j == 1 else np.eye(3))

    for f in (2, 3, 4, 5):
        bend(f, want)
    m[:3, 3] = np.array([0.033, 0.0, PLACE[0]]) - mc
    for x in np.arange(0.05, 0.02, -0.0004):
        m[:3, 3] = np.array([x, 0.0, PLACE[0]]) - mc
        h.place = m
        if far(h.skin()[palm]).min() < r + thick - 0.002:
            break
    goal = r + thick - 0.0006
    for f in (2, 3, 4, 5):
        seg = [np.flatnonzero(idx(f"finger{f}-{j}")) for j in (1, 2, 3)]
        near = np.concatenate(seg)
        ends = np.cumsum([len(q) for q in seg])[:-1]

        def cost(t):
            bend(f, t)
            d = [q.min() - goal for q in np.split(far(h.skin(h.rest[near], h.w[near])), ends)]
            return sum((q * 1000) ** 2 * (8 if q < 0 else 1) for q in d) + 0.0015 * ((t - want) ** 2).sum()

        best, t = min(
            (
                (cost(np.array(n)), np.array(n))
                for n in [
                    (a_, b_, c_)
                    for a_ in np.arange(10.0, 86, 12)
                    for b_ in np.arange(20.0, 105, 12)
                    for c_ in (10.0, 30, 50, 68)
                ]
            ),
            key=lambda q: q[0],
        )
        step = 6.0
        while step > 0.4:
            moved = False
            for j in range(3):
                for s_ in (step, -step):
                    n = t.copy()
                    n[j] = np.clip(n[j] + s_, (0, 5, 5)[j], (88, 108, 72)[j])
                    c = cost(n)
                    if c < best:
                        best, t, moved = c, n, True
            if not moved:
                step /= 2
        bend(f, t)
    # The thumb lies on the driver's side of the rim. A joint is this far from the middle of the rim, and turned this far round it.
    for b, gap, turn in (("finger1-1", 0.0175, 72), ("finger1-2", 0.0125, 96), ("finger1-3", 0.0098, 118)):
        G = h.globals()
        q, e = (G[b][:3, :3] @ v + G[b][:3, 3] for v in h.b[b])
        L = np.linalg.norm(e - q)
        t = math.radians(turn)
        d = r + gap
        aim = np.array([math.cos(t) * d, 0, math.sin(t) * d])
        side = (aim[0] - q[0]) ** 2 + (aim[2] - q[2]) ** 2
        aim[1] = q[1] + math.sqrt(max(L * L - side, (0.45 * L) ** 2))
        G3 = G[b][:3, :3]
        h.turn[b] = G3.T @ arc(e - q, aim - q) @ G3 @ h.turn.get(b, np.eye(3))
    # The arm goes straight back from the wrist.
    G = h.globals()
    own = h.w[:, 0] > 0.9
    back = h.skin()[own].mean(0) - h.joints()["wrist"][0]
    h.arm_turn = arc(back, np.array([0, 0, 1.0]))
    return h
