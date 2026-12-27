"""Makes four of the big tracks from downloaded models. Needs Python with numpy and Pillow.

    python3 -I tools/build_tracks.py motegi <folder with scene.gltf>

The names are motegi, motor_city, snow_pass and highway. Motegi and Motor City are whole
circuits: this gives their parts the names track_import.gd looks for (Road_, Ground_, Solid_,
Decal_ and Decor_), fills holes in the ground and closes side streets. The other two
downloads are only a short piece of road, so this builds a whole lap with their road, snow,
rock, trees and signs.

It writes assets/tracks/<name>/. For the two laps it makes up, it also writes the route in
resources/tracks/. Inside this script z is up, as in Blender, and everything is in metres.
"""
import json
import os
import re
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KINDS = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


# --- Reading a download -----------------------------------------------------------------

class Source:
    """All triangles of a glTF file, by material: corners, normals and UV."""

    def __init__(self, folder, scale=1.0):
        self.folder = folder
        self.g = json.load(open(f"{folder}/scene.gltf"))
        self.data = open(f"{folder}/scene.bin", "rb").read()
        parts = {}

        def walk(number, parent):
            node = self.g["nodes"][number]
            here = parent @ matrix(node)
            if "mesh" in node:
                turn = np.linalg.inv(here[:3, :3]).T
                for p in self.g["meshes"][node["mesh"]]["primitives"]:
                    if p.get("mode", 4) != 4:
                        continue
                    spots = self.read(p["attributes"]["POSITION"]) @ here[:3, :3].T + here[:3, 3]
                    corners = self.read(p["indices"]).reshape(-1, 3).astype(int)
                    ways = self.read(p["attributes"]["NORMAL"]) @ turn.T if "NORMAL" in p["attributes"] \
                        else np.tile([0.0, 1.0, 0.0], (len(spots), 1))
                    ways /= np.maximum(np.linalg.norm(ways, axis=1), 1e-9)[:, None]
                    uv = self.read(p["attributes"]["TEXCOORD_0"]) if "TEXCOORD_0" in p["attributes"] \
                        else np.zeros((len(spots), 2))
                    if np.linalg.det(here[:3, :3]) < 0:
                        corners = corners[:, ::-1]
                    up = lambda v: np.c_[v[:, 0], -v[:, 2], v[:, 1]]
                    name = self.g["materials"][p["material"]]["name"]
                    parts.setdefault(name, []).append((up(spots)[corners] * scale, up(ways)[corners], uv[corners]))
            for child in node.get("children", []):
                walk(child, here)

        for number in self.g["scenes"][self.g.get("scene", 0)]["nodes"]:
            walk(number, np.eye(4))
        self.parts = {k: tuple(np.concatenate([x[j] for x in v]) for j in range(3)) for k, v in parts.items()}

    def read(self, number):
        a = self.g["accessors"][number]
        view = self.g["bufferViews"][a["bufferView"]]
        kind = np.dtype(KINDS[a["componentType"]])
        n = SIZES[a["type"]]
        start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
        r = np.ndarray((a["count"], n), kind, self.data, start, (view.get("byteStride") or kind.itemsize * n, kind.itemsize))
        return np.array(r, float if kind.kind == "f" else kind)

    def picture(self, name, slot="baseColorTexture"):
        m = next(m for m in self.g["materials"] if m["name"] == name)
        t = m.get("pbrMetallicRoughness", {}).get(slot) or m.get(slot)
        if not t:
            return None
        return Image.open(f"{self.folder}/{self.g['images'][self.g['textures'][t['index']]['source']]['uri']}")


def matrix(node):
    if "matrix" in node:
        return np.array(node["matrix"], float).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = node.get("rotation", [0, 0, 0, 1])
    turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m[:3, :3] = turn * np.array(node.get("scale", [1, 1, 1]))
    m[:3, 3] = node.get("translation", [0, 0, 0])
    return m


def loose_parts(tris):
    """The number of the loose part that every triangle belongs to."""
    spots, inv = np.unique(tris.reshape(-1, 3).round(3), axis=0, return_inverse=True)
    inv = inv.reshape(-1, 3)
    group = np.arange(len(spots))
    while True:
        low = group[inv].min(1)
        new = group.copy()
        for c in range(3):
            np.minimum.at(new, inv[:, c], low)
        new = new[new]
        if (new == group).all():
            break
        group = new
    return np.unique(group[inv[:, 0]], return_inverse=True)[1].reshape(-1)


def face_normals(tris):
    n = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]


def wall_uv(tris, size, tall=None):
    """UV in metres: along the wall and up."""
    n = face_normals(tris)
    flat = np.abs(n[:, 2]) > 0.7
    along = np.stack([-n[:, 1], n[:, 0]], -1)
    along /= np.maximum(np.linalg.norm(along, axis=1), 1e-9)[:, None]
    u = (tris[..., :2] * along[:, None]).sum(-1)
    v = -tris[..., 2]
    u = np.where(flat[:, None], tris[..., 0], u)
    v = np.where(flat[:, None], tris[..., 1], v)
    return np.stack([u / size, v / (tall or size)], -1)


# --- Writing a track --------------------------------------------------------------------

class Model:
    def __init__(self, name, cell=400.0):
        self.name, self.cell = name, cell
        self.folder = f"{ROOT}/assets/tracks/{name}"
        os.makedirs(self.folder + "/textures", exist_ok=True)
        self.materials, self.images, self.cells, self.numbers = [], [], {}, {}

    def material(self, name, picture=None, mode="OPAQUE", color=None, rough=0.95, metal=0.0, limit=1024, cut=0.4):
        m = {"name": name, "doubleSided": True,
             "pbrMetallicRoughness": {"metallicFactor": metal, "roughnessFactor": rough}}
        if color is not None:
            m["pbrMetallicRoughness"]["baseColorFactor"] = [*color, 1.0]
        if picture is not None:
            clear = mode != "OPAQUE"
            im = picture.convert("RGBA" if clear else "RGB")
            if max(im.size) > limit:
                im = im.resize([max(4, x * limit // max(im.size)) for x in im.size], Image.LANCZOS)
            size = tuple(max(4, (x + 3) // 4 * 4) for x in im.size)
            if size != im.size:
                im = im.resize(size)
            uri = "textures/" + re.sub(r"[^A-Za-z0-9]+", "_", name).strip("_") + (".png" if clear else ".jpg")
            im.save(f"{self.folder}/{uri}", **({} if clear else {"quality": 92}))
            if uri not in self.images:
                self.images.append(uri)
            m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": self.images.index(uri)}
        if mode != "OPAQUE":
            m["alphaMode"] = mode
        if mode == "MASK":
            m["alphaCutoff"] = cut
        if name in self.numbers:
            self.materials[self.numbers[name]] = m
            return
        self.materials.append(m)
        self.numbers[name] = len(self.materials) - 1

    def keep_picture(self, name, picture):
        """A picture that only a shader of the game uses."""
        picture.convert("RGB").save(f"{self.folder}/textures/{name}.jpg", quality=92)

    def add(self, kind, name, tris, uv=None, normals=None):
        """kind is Road, Ground, Solid, Decal or Decor."""
        tris = np.asarray(tris, float)
        if not len(tris):
            return
        size = np.linalg.norm(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), axis=1)
        keep = size > 1e-6
        uv = np.zeros((len(tris), 3, 2)) if uv is None else np.asarray(uv, float)
        if normals is None:
            normals = np.repeat(face_normals(tris)[:, None], 3, 1)
        tris, uv, normals = tris[keep], uv[keep], np.asarray(normals, float)[keep]
        place = np.floor(tris.mean(1)[:, :2] / self.cell).astype(int)
        cells, where = np.unique(place, axis=0, return_inverse=True)
        where = where.ravel()
        for q, (x, y) in enumerate(cells):
            s = where == q
            self.cells.setdefault((kind, int(x), int(y)), []).append((self.numbers[name], tris[s], normals[s], uv[s]))

    def save(self):
        data, accessors, views, meshes, nodes = bytearray(), [], [], [], []

        def put(a, kind, target, limits=False):
            while len(data) % 4:
                data.append(0)
            views.append({"buffer": 0, "byteOffset": len(data), "byteLength": a.nbytes, "target": target})
            data.extend(a.tobytes())
            d = {"bufferView": len(views) - 1, "componentType": 5126 if a.dtype == np.float32 else 5125,
                 "count": a.size if kind == "SCALAR" else len(a), "type": kind}
            if limits:
                d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
            accessors.append(d)
            return len(accessors) - 1

        count = 0
        for (kind, x, y), pieces in sorted(self.cells.items(), key=lambda e: e[0]):
            origin = np.array([(x + 0.5) * self.cell, (y + 0.5) * self.cell, 0])
            primitives = []
            for number in sorted({p[0] for p in pieces}):
                t, n, uv = (np.concatenate([p[j] for p in pieces if p[0] == number]) for j in (1, 2, 3))
                turn = lambda v: np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1)
                all_ = np.concatenate([turn(t - origin), turn(n), uv], -1).reshape(-1, 8).astype(np.float32)
                own, index = np.unique(np.round(all_, 4), axis=0, return_inverse=True)
                index = index.ravel().astype(np.uint32)
                count += len(index) // 3
                ways = own[:, 3:6] / np.maximum(np.linalg.norm(own[:, 3:6], axis=1), 1e-6)[:, None]
                primitives.append({"attributes": {
                    "POSITION": put(own[:, :3].copy(), "VEC3", 34962, True),
                    "NORMAL": put(ways.astype(np.float32), "VEC3", 34962),
                    "TEXCOORD_0": put(own[:, 6:].copy(), "VEC2", 34962)},
                    "indices": put(index, "SCALAR", 34963), "material": number})
            name = f"{kind}_{x}_{y}".replace("-", "m")
            meshes.append({"name": name, "primitives": primitives})
            nodes.append({"name": name, "mesh": len(meshes) - 1, "translation": [origin[0], 0, -origin[1]]})
        g = {"asset": {"version": "2.0", "generator": "tools/build_tracks.py"}, "scene": 0,
             "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
             "materials": self.materials, "textures": [{"source": i, "sampler": 0} for i in range(len(self.images))],
             "images": [{"uri": u} for u in self.images],
             "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
             "accessors": accessors, "bufferViews": views,
             "buffers": [{"uri": f"{self.name}.bin", "byteLength": len(data)}]}
        if not self.images:
            for key in ("textures", "images", "samplers"):
                del g[key]
        json.dump(g, open(f"{self.folder}/{self.name}.gltf", "w"))
        open(f"{self.folder}/{self.name}.bin", "wb").write(data)
        print(f"{self.name}: {count} triangles, {len(nodes)} parts, {sum(len(m['primitives']) for m in meshes)} surfaces")


# --- Routes -----------------------------------------------------------------------------

def spread(points, step):
    """The same closed line with a point every few metres."""
    q = np.r_[points, points[:1]]
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    n = int(d[-1] / step)
    t = np.arange(n) * d[-1] / n
    return np.stack([np.interp(t, d, q[:, i]) for i in range(q.shape[1])], -1)


def soften(values, width):
    k = np.hanning(2 * width + 3)[1:-1]
    k /= k.sum()
    v = np.asarray(values, float)
    if v.ndim == 1:
        return np.convolve(np.r_[v[-width:], v, v[:width]], k, "valid")
    return np.stack([soften(v[:, i], width) for i in range(v.shape[1])], -1)


def make_route(corners, width):
    """A smooth closed line near these corners, with a point every 2 m."""
    return spread(soften(spread(np.array(corners, float), 2.0), width), 2.0)


def rights(route):
    f = np.roll(route, -1, 0) - np.roll(route, 1, 0)
    f = f[:, :2] / np.linalg.norm(f[:, :2], axis=1)[:, None]
    return np.stack([f[:, 1], -f[:, 0]], -1)


def write_route(name, route, step=8.0):
    """The Curve3D that the game drives along. y is up there, and z is towards us."""
    p = spread(route, step)
    p = np.stack([p[:, 0], p[:, 2], -p[:, 1]], -1)
    h = (np.roll(p, -1, 0) - np.roll(p, 1, 0)) / 6
    order = [*range(len(p)), 0]
    numbers = ",".join(f"{v:.3f}" for i in order for v in (*(-h[i]), *h[i], *p[i]))
    with open(f"{ROOT}/resources/tracks/{name}.tres", "w") as f:
        f.write(f'[gd_resource type="Curve3D" format=3]\n\n[resource]\nbake_interval = 3.0\n_data = {{\n'
                f'"points": PackedVector3Array({numbers}),\n"tilts": PackedFloat32Array({",".join("0" for _ in order)})\n}}\n'
                f'point_count = {len(order)}\n')


def read_route(name):
    text = open(f"{ROOT}/resources/tracks/{name}.tres").read()
    v = np.array([float(x) for x in re.search(r"PackedVector3Array\((.*?)\)", text)[1].split(",")]).reshape(-1, 9)
    p = v[:-1, 6:]
    return spread(np.stack([p[:, 0], -p[:, 2], p[:, 1]], -1), 2.0)


# --- Shapes -----------------------------------------------------------------------------

def ribbon(rows, v, u, closed=True):
    """Triangles between lines of points. rows is (along, across, 3), v is along, u across."""
    n, m = rows.shape[:2]
    if closed:
        rows = np.concatenate([rows, rows[:1]])
        n += 1
    a, b, c, d = rows[:-1, :-1], rows[:-1, 1:], rows[1:, 1:], rows[1:, :-1]
    uv = np.stack(np.broadcast_arrays(np.asarray(v, float)[:n, None], np.asarray(u, float)[None]), -1)
    ua, ub, uc, ud = uv[:-1, :-1], uv[:-1, 1:], uv[1:, 1:], uv[1:, :-1]
    # Smooth normals from the neighbours.
    al = np.roll(rows[:-1], -1, 0) - np.roll(rows[:-1], 1, 0) if closed else np.gradient(rows, axis=0)
    if closed:
        al = np.concatenate([al, al[:1]])
    ac = np.gradient(rows, axis=1)
    nn = np.cross(ac, al)
    nn /= np.maximum(np.linalg.norm(nn, axis=-1), 1e-9)[..., None]
    na, nb, nc, nd = nn[:-1, :-1], nn[:-1, 1:], nn[1:, 1:], nn[1:, :-1]
    join = lambda *p: np.stack(p, -2).reshape(-1, 3, p[0].shape[-1])
    tris = np.concatenate([join(a, b, c), join(a, c, d)])
    return tris, np.concatenate([join(ua, ub, uc), join(ua, uc, ud)]), np.concatenate([join(na, nb, nc), join(na, nc, nd)])


def beside(route, side, up, offset):
    """The line this far to the right of the route."""
    return np.stack([route[:, 0] + side[:, 0] * offset, route[:, 1] + side[:, 1] * offset, route[:, 2] + up], -1)


def box(low, high):
    x0, y0, z0 = low
    x1, y1, z1 = high
    q = [((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)), ((x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)),
         ((x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)), ((x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)),
         ((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)), ((x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0))]
    return np.array([t for a, b, c, d in q for t in ((a, b, c), (a, c, d))], float)


def place(tris, spot, right):
    """Moves a shape so that its x goes to the right of the road, and y forwards."""
    r = np.array([right[0], right[1], 0.0])
    f = np.array([-right[1], right[0], 0.0])
    return tris[..., :1] * r + tris[..., 1:2] * f + tris[..., 2:] * np.array([0, 0, 1.0]) + spot


def noise(x, y, seed=0):
    """Smooth random hills between -1 and 1."""
    r = np.random.default_rng(seed)
    table = r.random((256, 256)) * 2 - 1
    total, size, share = 0.0, 1.0, 0.5
    for octave in range(4):
        a, b = x * size + 37.3 * octave, y * size + 11.7 * octave
        i, j = np.floor(a).astype(int), np.floor(b).astype(int)
        s, t = a - i, b - j
        s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t)
        g = lambda p, q: table[p % 256, q % 256]
        total = total + share * ((g(i, j) * (1 - s) + g(i + 1, j) * s) * (1 - t) + (g(i, j + 1) * (1 - s) + g(i + 1, j + 1) * s) * t)
        size, share = size * 2, share * 0.5
    return total


def ease(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


class Land:
    """Hills around a road. The land is as high as the road beside it."""

    def __init__(self, line, flat, hills):
        self.line, self.flat, self.hills = line[::2], flat, hills

    def at(self, x, y):
        """Heights, and distances to the road."""
        shape = np.shape(x)
        x, y = np.ravel(x), np.ravel(y)
        height, near = np.empty(len(x)), np.empty(len(x))
        for s in range(0, len(x), 4000):
            d = np.hypot(x[s:s + 4000, None] - self.line[None, :, 0], y[s:s + 4000, None] - self.line[None, :, 1])
            near[s:s + 4000] = d.min(1)
            w = 1.0 / np.maximum(d, 0.5) ** 3.5
            height[s:s + 4000] = (w * self.line[None, :, 2]).sum(1) / w.sum(1)
        height += self.hills(x, y, np.maximum(near - self.flat, 0))
        return height.reshape(shape), near.reshape(shape)

    def grid(self, step, margin):
        """Triangles of the land, a bit lower under the road, and their normals."""
        low, high = self.line[:, :2].min(0) - margin, self.line[:, :2].max(0) + margin
        xs, ys = np.arange(low[0], high[0], step), np.arange(low[1], high[1], step)
        x, y = np.meshgrid(xs, ys)
        z, near = self.at(x, y)
        ways = np.stack([-np.gradient(z, step, axis=1), -np.gradient(z, step, axis=0), np.ones_like(z)], -1)
        ways /= np.linalg.norm(ways, axis=-1)[..., None]
        z = np.where(near < self.flat - step * 0.75, z - 2.0, z)
        p = np.stack([x, y, z], -1)
        out, normals = [], []
        for corners in (((0, 0), (0, 1), (1, 1)), ((0, 0), (1, 1), (1, 0))):
            pick = lambda v: np.stack([v[i:v.shape[0] - 1 + i, j:v.shape[1] - 1 + j] for i, j in corners], 2).reshape(-1, 3, 3)
            out.append(pick(p))
            normals.append(pick(ways))
        tris, normals = np.concatenate(out), np.concatenate(normals)
        # Nothing is needed right under the road.
        middle = tris.mean(1)
        _, near = self.at(middle[:, 0], middle[:, 1])
        keep = near > self.flat - step * 2.5
        return tris[keep], normals[keep]


def crossed(spots, tall, wide, rects, turn):
    """Trees made of two crossed pictures. rects are u0, v0, u1, v1 with v0 at the top."""
    tris, uvs = [], []
    for k in (0.0, np.pi / 2):
        way = np.stack([np.cos(turn + k), np.sin(turn + k), 0 * turn], -1) * (wide / 2)[:, None]
        top = np.array([0, 0, 1.0]) * tall[:, None]
        a, b, c, d = spots - way, spots + way, spots + way + top, spots - way + top
        ua, ub = rects[:, [0, 3]], rects[:, [2, 3]]
        uc, ud = rects[:, [2, 1]], rects[:, [0, 1]]
        tris += [np.stack([a, b, c], 1), np.stack([a, c, d], 1)]
        uvs += [np.stack([ua, ub, uc], 1), np.stack([ua, uc, ud], 1)]
    return np.concatenate(tris), np.concatenate(uvs)


def add_start(model, route, line, half, tall=6.2, height=None):
    """A chequered line, and a banner with the game's logo over it. height gives the height of the road
    at some spots, where it isn't level."""
    side = rights(route)
    i = int(line / 2.0)
    squares = Image.new("L", (64, 16), 235)
    d = ImageDraw.Draw(squares)
    for x in range(8):
        for y in range(2):
            if (x + y) % 2:
                d.rectangle([x * 8, y * 8, x * 8 + 7, y * 8 + 7], fill=22)
    model.material("START_SQUARES", squares, "BLEND", rough=0.8)
    rows = np.stack([beside(route[i:i + 2], side[i:i + 2], 0.03, o) for o in np.linspace(-half, half, 7)], 1)
    rows[1] = rows[0] + (rows[1] - rows[0]) * 0.45
    if height is not None:
        rows[..., 2] = height(rows) + 0.03
    t, uv, n = ribbon(rows, [0, 1], np.linspace(0, half / 1.6, 7), closed=False)
    model.add("Decal", "START_SQUARES", t, uv[..., ::-1], n)
    banner = Image.new("RGB", (1024, 128), (14, 14, 17))
    for k in range(0, 1024, 16):
        for y in (0, 1):
            if (k // 16 + y) % 2:
                ImageDraw.Draw(banner).rectangle([k, y * 8, k + 15, y * 8 + 7], fill=(230, 230, 230))
                ImageDraw.Draw(banner).rectangle([k, 112 + y * 8, k + 15, 119 + y * 8], fill=(230, 230, 230))
    logo = Image.open(f"{ROOT}/assets/logo/logo.png").convert("RGBA")
    logo = logo.crop(logo.getbbox())
    logo.thumbnail((700, 88), Image.LANCZOS)
    banner.paste(logo, ((1024 - logo.width) // 2, 64 - logo.height // 2), logo)
    model.material("START_BANNER", banner, rough=0.6)
    model.material("START_POSTS", color=(0.25, 0.26, 0.28), rough=0.5, metal=0.6)
    wide = half + 1.6
    spot = route[i]
    for x in (-wide, wide):
        model.add("Solid", "START_POSTS", place(box((x - 0.18, 0.6, -1.0), (x + 0.18, 0.96, tall + 1.7)), spot, side[i]))
    model.add("Decor", "START_POSTS", place(box((-wide, 0.65, tall), (wide, 0.9, tall + 1.6)), spot, side[i]))
    for y, u in ((0.6, (0, 1)), (0.95, (1, 0))):
        a, b, c, d = (-wide, y, tall), (wide, y, tall), (wide, y, tall + 1.6), (-wide, y, tall + 1.6)
        model.add("Decor", "START_BANNER", place(np.array([(a, b, c), (a, c, d)], float), spot, side[i]),
                  [[(u[0], 1), (u[1], 1), (u[1], 0)], [(u[0], 1), (u[1], 0), (u[0], 0)]])


def fill_ground(model, name, tris, size, step, margin, route, sink=0.45):
    """Ground under everything, so there are no holes. It follows the ground around it."""
    middle = tris.mean(1)
    low, high = middle[:, :2].min(0) - margin, middle[:, :2].max(0) + margin
    wide = np.ceil((high - low) / step).astype(int) + 1
    lowest, count = np.full(wide, 1e9), np.zeros(wide)
    for w in ((1 / 3, 1 / 3, 1 / 3), (0.8, 0.1, 0.1), (0.1, 0.8, 0.1), (0.1, 0.1, 0.8), (0.5, 0.5, 0), (0, 0.5, 0.5), (0.5, 0, 0.5)):
        p = np.einsum("ijk,j->ik", tris, np.array(w))
        i = np.floor((p[:, :2] - low) / step).astype(int)
        np.minimum.at(lowest, tuple(i.T), p[:, 2])
        np.add.at(count, tuple(i.T), 1)
    known = count > 0
    z = np.where(known, lowest, 0)
    have = known.copy()
    # Spread the heights into the holes, then smooth them.
    while not have.all():
        s, c = np.zeros_like(z), np.zeros_like(z)
        pad, hp = np.pad(z * have, 1), np.pad(have.astype(float), 1)
        for dx, dy in ((0, 1), (2, 1), (1, 0), (1, 2), (0, 0), (2, 2), (0, 2), (2, 0)):
            s += pad[dx:dx + z.shape[0], dy:dy + z.shape[1]]
            c += hp[dx:dx + z.shape[0], dy:dy + z.shape[1]]
        new = ~have & (c > 0)
        z[new] = s[new] / c[new]
        have |= new
    for turn in range(60):
        p = np.pad(z, 1, mode="edge")
        z = np.where(known, z, (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) / 4)
    z = z - np.where(known, sink, sink * 0.4)
    x, y = np.meshgrid(low[0] + (np.arange(wide[0]) + 0.5) * step, low[1] + (np.arange(wide[1]) + 0.5) * step, indexing="ij")
    # Well below the route, so that it never blocks a tunnel.
    for spot in route[::3]:
        near = np.hypot(x - spot[0], y - spot[1]) < step * 2.2
        z[near] = np.minimum(z[near], spot[2] - 1.5)
    p = np.stack([x, y, z], -1)
    ways = np.stack([-np.gradient(z, step, axis=0), -np.gradient(z, step, axis=1), np.ones_like(z)], -1)
    ways /= np.linalg.norm(ways, axis=-1)[..., None]
    for corners in (((0, 0), (1, 0), (1, 1)), ((0, 0), (1, 1), (0, 1))):
        pick = lambda v: np.stack([v[i:v.shape[0] - 1 + i, j:v.shape[1] - 1 + j] for i, j in corners], 2).reshape(-1, 3, 3)
        t = pick(p)
        model.add("Ground", name, t, t[..., :2] / size, pick(ways))


# --- The four tracks --------------------------------------------------------------------

def clear_share(picture):
    if picture is None or picture.mode in ("RGB", "L", "1"):
        return 0.0
    return float((np.asarray(picture.convert("RGBA"))[..., 3] < 128).mean())


def build_motegi(folder):
    """Twin Ring Motegi, the road course. The model's units are 0.001 m."""
    scale = MOTEGI_SCALE
    s = Source(folder, scale)
    m = Model("motegi")
    roads = ("ROAD", "RMBL", "PITCONCRETE", "GRVL")
    decor = ("TREE", "Tree", "V_TREES", "FPOLE", "SIGN", "GSPLATE", "LIGHTA", "GRLTA", "RDLTA", "YLLT", "F_SIGN", "BKA", "SGNBACK", "CONE2", "BLACK01")
    ground = []
    for old, (t, n, uv) in s.parts.items():
        name = old.replace(".002", "")
        # Every kind of tree starts with TREE, and every lawn with GRASS.
        name = {"Tree": "TREE_ROUND", "V_TREESB_DBL": "TREE_WOODS", "grsROADPADDOCK": "GRASSPADDOCK", "GRVL": "GRVL_MOTEGI"}.get(name, name)
        im = s.picture(old)
        mode = "MASK" if clear_share(im) > 0.03 else "OPAQUE"
        if name == "TREE12A" or name == "SKID2":
            continue
        up = float(np.abs(face_normals(t)[:, 2]).mean())
        kind = "Solid"
        if old.startswith("GRASS") or old.startswith("grs"):
            kind = "Ground"
        elif old.startswith(roads) and up > 0.6:
            kind = "Road"
        elif old.startswith("SFLINE"):
            kind, t = "Decal", t + [0, 0, 0.012]
        elif old.startswith(decor) or (mode == "MASK" and not old.startswith("FENCE")):
            kind = "Decor"
        m.material(name, im, mode, rough=0.95, limit=2048 if kind in ("Road", "Ground") else 1024)
        m.add(kind, name, t, uv, n)
        if kind in ("Road", "Ground"):
            ground.append(t)
    m.material("GRASS_AROUND", s.picture("GRASSOUT.002"))
    fill_ground(m, "GRASS_AROUND", np.concatenate(ground), 12.0, 10.0, 260.0, read_route("motegi"))
    m.save()


MOTEGI_SCALE = 0.001002
CITY_SCALE = 60.0
# Numbers of Motor City's materials: road pictures, and pictures whose clear parts became black
# or white when the model was made.
CITY_ROADS = {30, 31, 32, 53, 58, 63, 64, 65, 69, 77, 78, 82, 83, 84, 85, 95, 96}
CITY_BLACK = {23: 40, 24: 14, 27: 90, 39: 30, 40: 14, 62: 20, 94: 26}
CITY_WHITE = {20, 36, 45, 79, 93}


def clean_city(folder):
    """Motor City's triangles in metres, by material number, and names for the surfaces that
    lost their picture: water, asphalt, brick, wall, concrete and rust."""
    s = Source(folder, CITY_SCALE)
    parts = {}
    for name, (t, n, uv) in s.parts.items():
        number = re.fullmatch(r"material_075(?:_(\d+))?(?:\.001)?", name)
        if number:
            key = int(number[1]) if number[1] else 1000
            parts.setdefault(key, []).append((t, n, uv))
            continue
        group = loose_parts(t)
        order = np.argsort(group, kind="stable")
        starts = np.r_[np.where(np.diff(np.r_[-1, group[order]]))[0], len(t)]
        ways = face_normals(t)
        for a, b in zip(starts[:-1], starts[1:]):
            i = order[a:b]
            low, high = t[i].reshape(-1, 3).min(0), t[i].reshape(-1, 3).max(0)
            size = high - low
            flat = np.abs(ways[i, 2]) > 0.7
            x, y = (low + high)[:2] / 2 / CITY_SCALE
            if size[0] > 900 and size[1] > 900:
                kinds = ["water", "water"]
            elif 21.2 < x < 24.8 and 9.7 < y < 12.8 and high[2] > 5:
                kinds = ["rust", "concrete"]
            elif (26 < x < 27.5 and 7.4 < y < 14.6) or (high[2] > 25 and size[:2].max() < 150 and x > 18 and y > 7):
                kinds = ["steel", "steel"]
            elif size[2] > 18:
                kinds = ["brick", "concrete"]
            elif size[2] > 5:
                kinds = ["wall", "concrete"]
            else:
                kinds = ["concrete", "asphalt" if high[2] < 3 and size[:2].min() > 5 else "concrete"]
            for kind, j in ((kinds[0], i[~flat]), (kinds[1], i[flat])):
                if len(j):
                    size_ = {"brick": (13.0, 16.0), "wall": (4.0, 4.0), "water": (40.0, 40.0), "asphalt": (9.0, 9.0)}.get(kind, (5.0, 5.0))
                    parts.setdefault(kind, []).append((t[j], n[j], wall_uv(t[j], *size_)))
    return s, {k: tuple(np.concatenate([p[j] for p in v]) for j in range(3)) for k, v in parts.items()}


def to_route(spots, route):
    """The distance of every spot to the route, and the height of the route there."""
    near, level = np.empty(len(spots)), np.empty(len(spots))
    for i in range(0, len(spots), 6000):
        d = np.hypot(spots[i:i + 6000, None, 0] - route[None, :, 0], spots[i:i + 6000, None, 1] - route[None, :, 1])
        near[i:i + 6000], level[i:i + 6000] = d.min(1), route[d.argmin(1), 2]
    return near, level


def flatten(tris, route):
    """The streets are thin layers on top of each other, with steps of up to 30 cm. Near the
    route they become almost flat: enough to keep the layers apart, but no bumps."""
    spots = tris.reshape(-1, 3).copy()
    i = np.where(np.abs(spots[:, 2]) < 0.36)[0]
    if len(i):
        near, level = to_route(spots[i], route)
        share = 1.0 - 0.88 * (1.0 - ease((near - 9.0) / 6.0)) * (level < 0.3)
        spots[i, 2] *= share
    return spots.reshape(-1, 3, 3)


def in_the_way(tris, route):
    """Triangles of things that stand on the route."""
    group = loose_parts(tris)
    near, level = to_route(tris.mean(1), route)
    hit = (near < CITY_CLEAR) & (tris[..., 2].max(1) > level + 0.3) & (tris[..., 2].min(1) < level + 4.0)
    return np.isin(group, np.unique(group[hit]))


def city_picture(s, number):
    if isinstance(number, str):
        number = {"asphalt": 85, "brick": 75, "wall": 46, "concrete": 91, "rust": 29, "steel": 21}[number]
    im = s.picture("material_075" + ("" if number == 1000 else f"_{number}")).convert("RGB")
    if number not in CITY_BLACK and number not in CITY_WHITE:
        return im, "OPAQUE"
    a = np.asarray(im).astype(int)
    if number in CITY_BLACK:
        clear = a.max(-1) < CITY_BLACK[number]
    else:
        clear = a.min(-1) > 236
    # Fill the clear parts with the usual colour, so that no dark edge shows.
    a[clear] = a[~clear].mean(0) if number != 27 else 225
    return Image.fromarray(np.dstack([a, np.where(clear, 0, 255)]).astype(np.uint8), "RGBA"), "MASK"


def build_motor_city(folder):
    s, parts = clean_city(folder)
    route = read_route("motor_city")
    m = Model("motor_city")
    m.material("WATER", color=(0.05, 0.085, 0.09), rough=0.08, metal=0.0)
    ground = []
    walls = []
    for key, (t, n, uv) in parts.items():
        if key == "water":
            m.add("Ground", "WATER", np.concatenate([t[..., :2], np.full_like(t[..., :1], CITY_WATER)], -1), uv)
            continue
        if key == 70:
            continue
        t = flatten(t, route)
        if key not in CITY_ROADS and key != "asphalt":
            keep = ~in_the_way(t, route)
            t, n, uv = t[keep], n[keep], uv[keep]
        im, mode = city_picture(s, key)
        name = f"CITY_{key}" if key != 1000 else "CITY_"
        flat = (np.abs(face_normals(t)[:, 2]) > 0.8)
        low = t[..., 2].max(1) < 1.2
        if mode == "MASK" and key in (20, 27, 40):
            m.material(name, im, "BLEND")
            m.add("Decal", name, t[flat & low] + [0, 0, 0.012], uv[flat & low], n[flat & low])
            continue
        m.material(name, im, mode)
        rest = np.ones(len(t), bool)
        if mode == "OPAQUE" and (key in CITY_ROADS or key == "asphalt"):
            rest = ~flat
            m.add("Road", name, t[flat], uv[flat], n[flat])
            ground.append(t[flat & low])
        elif mode == "OPAQUE":
            pave = flat & low
            rest = ~pave
            if pave.any():
                m.material("PAVE_" + name, im)
                m.add("Road", "PAVE_" + name, t[pave], uv[pave], n[pave])
                ground.append(t[pave])
        t, n, uv = t[rest], n[rest], uv[rest]
        if not len(t):
            continue
        # Cars only hit big things. Posts and boxes at the road side are for looks.
        group = loose_parts(t)
        lowest, highest = np.full((group.max() + 1, 3), 1e9), np.full((group.max() + 1, 3), -1e9)
        np.minimum.at(lowest, group, t.min(1))
        np.maximum.at(highest, group, t.max(1))
        size = highest - lowest
        solid = ((size[:, :2].max(1) > 2.5) & (size[:, 2] > 0.5) & (lowest[:, 2] < 13.0))[group]
        m.add("Solid", name, t[solid], uv[solid], n[solid])
        m.add("Decor", name, t[~solid], uv[~solid], n[~solid])
        walls.append(t[solid])
    m.material("CITY_GROUND", s.picture("material_075_18"))
    m.material("CITY_BLOCKS", s.picture("material_075_91"), color=(0.95, 0.93, 0.9))
    city_blocks(m, route, np.concatenate(walls), np.concatenate(ground))
    x0, y0, x1, y1 = [v * CITY_SCALE for v in (-14, -36, 58, 48)]
    a, b, c, d = (x0, y0, -0.9), (x1, y0, -0.9), (x1, y1, -0.9), (x0, y1, -0.9)
    t = np.array([(a, b, c), (a, c, d)], float)
    m.add("Ground", "CITY_GROUND", t, t[..., :2] / 8.0)
    # The street is made of hundreds of pieces. This closes the thin gaps between them.
    m.material("PAVE_CITY_GROUND", s.picture("material_075_18"))
    side, low = rights(route), route[:, 2] < 0.05
    for i in np.where(low & np.roll(low, -1))[0]:
        j = [i, (i + 1) % len(route)]
        rows = np.stack([beside(route[j], side[j], 0.0, x) for x in np.linspace(-12.0, 12.0, 4)], 1)
        rows[..., 2] = -0.05
        q, _, w = ribbon(rows, [0, 1], np.zeros(4), closed=False)
        m.add("Road", "PAVE_CITY_GROUND", q, q[..., :2] / 8.0, w)
    write_route("motor_city", clear_city(m, route))
    m.save()


CITY_START = 150.0
# The height of the water in the harbour. The big ground plane is at -0.9.
CITY_WATER = -0.6


def dots(tris, gap):
    """Points all over these triangles, at most this far apart."""
    long = np.linalg.norm(tris - np.roll(tris, 1, 1), axis=2).max(1)
    out = []
    for n in range(1, int(min(long.max(), 400.0) / gap) + 2):
        t = tris[np.ceil(np.minimum(long, 400.0) / gap).astype(int) == n]
        if len(t):
            i, j = np.meshgrid(np.arange(n + 1), np.arange(n + 1))
            w = np.stack([i.ravel(), j.ravel()], -1)
            w = w[w.sum(1) <= n] / n
            w = np.c_[w, 1 - w.sum(1)]
            out.append(np.einsum("ijk,lj->ilk", t, w).reshape(-1, 3))
    return np.concatenate(out)


class Walls:
    """Where the walls near a route are, on a fine grid seen from above."""
    GAP = 0.4
    FURTHEST = 20.0

    def __init__(self, route, tris, low=0.3, high=1.2):
        """Only things between these heights above the road stop a car."""
        room = self.FURTHEST + 8.0
        self.start = route[:, :2].min(0) - room
        size = np.ptp(route[:, :2], axis=0) + 2 * room
        ground = route[::4]
        middle = tris.mean(1)
        reach = np.linalg.norm(tris - middle[:, None], axis=2).max(1)
        near, height = np.empty(len(tris)), np.empty(len(tris))
        for s in range(0, len(tris), 20000):
            d = np.hypot(middle[s:s + 20000, None, 0] - ground[:, 0], middle[s:s + 20000, None, 1] - ground[:, 1])
            near[s:s + 20000], height[s:s + 20000] = d.min(1), ground[d.argmin(1), 2]
        use = (near < reach + room) & (tris[..., 2].min(1) < height + high) & (tris[..., 2].max(1) > height + low)
        self.grid = np.zeros(np.ceil(size / self.GAP).astype(int) + 1, bool)
        p = dots(tris[use], self.GAP)
        i = np.floor((p[:, :2] - self.start) / self.GAP).astype(int)
        ok = ((i >= 0) & (i < self.grid.shape)).all(1)
        p, i = p[ok], i[ok]
        # The height of the road there, looked up on a coarse grid.
        cells, back = np.unique(i // 20, axis=0, return_inverse=True)
        spots = (cells + 0.5) * 20 * self.GAP + self.start
        level = np.array([ground[np.hypot(*(ground[:, :2] - q).T).argmin(), 2] for q in spots])[back.ravel()]
        tall = (p[:, 2] > level + low) & (p[:, 2] < level + high)
        self.grid[tuple(i[tall].T)] = True

    def free_width(self, route):
        """How far a car can go to the left and to the right before it hits something."""
        side = rights(route)
        far = np.arange(0.0, self.FURTHEST, self.GAP / 2)
        out = []
        for way in (-1, 1):
            q = route[:, None, :2] + way * side[:, None] * far[None, :, None]
            i = np.clip(np.floor((q - self.start) / self.GAP).astype(int), 0, np.array(self.grid.shape) - 1)
            hit = self.grid[i[..., 0], i[..., 1]]
            out.append(np.where(hit.any(1), far[hit.argmax(1)], self.FURTHEST))
        return out


def read_model(name):
    """A track that this script made before, to change it without the download."""
    m = Model(name)
    g = json.load(open(f"{m.folder}/{name}.gltf"))
    data = open(f"{m.folder}/{name}.bin", "rb").read()
    m.materials, m.images = g["materials"], [i["uri"] for i in g["images"]]
    m.numbers = {x["name"]: i for i, x in enumerate(m.materials)}

    def get(number):
        a = g["accessors"][number]
        n = SIZES[a["type"]]
        return np.frombuffer(data, KINDS[a["componentType"]], a["count"] * n,
                             g["bufferViews"][a["bufferView"]]["byteOffset"]).reshape(-1, n)

    turn = lambda v: np.stack([v[..., 0], -v[..., 2], v[..., 1]], -1).astype(float)
    for node in g["nodes"]:
        kind, x, y = node["name"].split("_")
        for p in g["meshes"][node["mesh"]]["primitives"]:
            i = get(p["indices"]).reshape(-1, 3)
            spots = turn(get(p["attributes"]["POSITION"]) + np.array(node["translation"], float))
            m.cells.setdefault((kind, int(x.replace("m", "-")), int(y.replace("m", "-"))), []).append(
                (p["material"], spots[i], turn(get(p["attributes"]["NORMAL"]))[i], get(p["attributes"]["TEXCOORD_0"])[i].astype(float)))
    return m


def around(values, reach, pick):
    """The lowest (np.min) or highest (np.max) value near every point of a closed line."""
    return pick([np.roll(values, k) for k in range(-reach, reach + 1)], axis=0)


class Street:
    """Looks up quickly where something is, seen from the route."""
    CELL = 0.5
    ROOM = 18.0

    def __init__(self, route):
        self.route, self.side = route, rights(route)
        self.start = route[:, :2].min(0) - self.ROOM - 2.0
        size = np.ceil((np.ptp(route[:, :2], axis=0) + 2 * self.ROOM + 4.0) / self.CELL).astype(int) + 1
        self.nearest, far = np.full(size, -1), np.full(size, self.ROOM)
        n = int(self.ROOM / self.CELL)
        for i, spot in enumerate(route[:, :2]):
            x, y = ((spot - self.start) / self.CELL).astype(int)
            part = np.s_[x - n:x + n + 1, y - n:y + n + 1]
            cx = (np.arange(x - n, x + n + 1) + 0.5) * self.CELL + self.start[0] - spot[0]
            cy = (np.arange(y - n, y + n + 1) + 0.5) * self.CELL + self.start[1] - spot[1]
            d = np.hypot(cx[:, None], cy[None])
            closer = d < far[part]
            far[part][closer] = d[closer]
            self.nearest[part][closer] = i

    def find(self, spots):
        """The spots near the street: which ones, the nearest point of the route, how far to the
        right of it, and how high above it."""
        c = np.floor((spots[:, :2] - self.start) / self.CELL).astype(int)
        which = np.where(((c >= 0) & (c < self.nearest.shape)).all(1))[0]
        i = self.nearest[tuple(c[which].T)]
        which, i = which[i >= 0], i[i >= 0]
        away = spots[which] - self.route[i]
        return which, i, (away[:, :2] * self.side[i]).sum(1), away[:, 2]


def free_street(route, tris):
    """How far it is from the route to the first of these things, on the left and the right."""
    street, room = Street(route), Street.ROOM
    low, high = tris.min(1), tris.max(1)
    use = ((high[:, :2] > route[:, :2].min(0) - room) & (low[:, :2] < route[:, :2].max(0) + room)).all(1) \
        & (high[:, 2] > route[:, 2].min() + 0.4) & (low[:, 2] < route[:, 2].max() + 1.6)
    _, i, aside, up = street.find(dots(tris[use], 0.4))
    stops = (up > 0.4) & (up < 1.6)
    out = []
    for way in (-1, 1):
        free = np.full(len(route), 30.0)
        here = stops & (aside * way > 0)
        np.minimum.at(free, i[here], np.abs(aside[here]))
        out.append(free)
    return out


def clear_city(m, route):
    """Takes everything off the street and puts one painted barrier along each side. Cars
    can't hit or drive through anything else. Returns the route, moved to the middle of the
    narrow places."""
    old = {m.numbers[n] for n in ("CITY_BLOCKS", "CITY_BARRIER", "START_SQUARES", "START_BANNER", "START_POSTS") if n in m.numbers}
    for key in m.cells:
        m.cells[key] = [p for p in m.cells[key] if p[0] not in old]
    # All loose parts: which triangles they have, and how big they are.
    where, lows, highs, owner, tris, total = [], [], [], [], [], 0
    for key, pieces in m.cells.items():
        for number, piece in enumerate(pieces):
            if key[0] == "Decal":
                continue
            group = loose_parts(piece[1])
            low, high = np.full((group.max() + 1, 3), 1e9), np.full((group.max() + 1, 3), -1e9)
            np.minimum.at(low, group, piece[1].min(1))
            np.maximum.at(high, group, piece[1].max(1))
            where.append((key, number, total, group))
            lows.append(low), highs.append(high), owner.append(group + total), tris.append(piece[1])
            total += len(low)
    low, high, owner, tris = (np.concatenate(x) for x in (lows, highs, owner, tris))
    size = high - low
    wide = np.maximum(size[:, 0], size[:, 1])
    # Boxes, posts, bins and short low walls go away. Buildings and long walls stay, and the
    # barrier passes in front of them.
    small = (wide < CITY_SMALL) | ((wide < CITY_LOW) & (size[:, 2] < 1.3))
    left, right = free_street(route, tris[~small[owner]])
    print("without small things, narrowest", *(f"{x.min():.1f} m at {2 * x.argmin()} m," for x in (left, right)))
    # To the middle of narrow places.
    left, right = (around(np.minimum(x, 6.0), 6, np.min) for x in (left, right))
    move = soften((right - left) / 2, 16)
    side = rights(route)
    route = np.c_[route[:, :2] + side * move[:, None], route[:, 2]]
    side = rights(route)
    edges = []
    for free in free_street(route, tris[~small[owner]]):
        # The barrier may stand in the wall of a house: only its front has to be free.
        free = np.minimum(free - 0.12, CITY_EDGE)
        edge = around(free, 3, np.min)
        for _ in range(60):
            edge = np.minimum(free, (np.roll(edge, 1) + 2 * edge + np.roll(edge, -1)) / 4)
        edges.append(edge)
    print("street, to the left and right:", *(f"{e.min():.1f} to {e.max():.1f} m, usually {np.median(e):.1f}, narrowest at {2 * e.argmin()};" for e in edges))
    # The small things that reach over the barriers.
    pick, street = np.where(small[owner])[0], Street(route)
    gone = np.zeros(total, bool)
    for w in ((1, 0, 0), (0, 1, 0), (0, 0, 1), (.5, .5, 0), (0, .5, .5), (.5, 0, .5), (.34, .33, .33)):
        which, i, aside, up = street.find(np.einsum("ijk,j->ik", tris[pick], np.array(w, float)))
        room = np.where(aside < 0, edges[0][i], edges[1][i]) + CITY_THICK + 0.1
        gone[owner[pick[which[(np.abs(aside) < room) & (up > 0.12) & (up < CITY_TALL)]]]] = True
    # Pavements and road markings are thin and lie on the ground.
    gone &= high[:, 2] - low[:, 2] + np.abs(low[:, 2]) > 0.12
    # What hung on a pole goes with it.
    for _ in range(2):
        posts = np.where(gone & (size[:, 2] > 2.5))[0]
        for i in np.where(small & ~gone & (size.max(1) < 5.0) & (low[:, 2] > 1.5))[0]:
            gone[i] = ((low[posts] - 0.15 < high[i]) & (high[posts] + 0.15 > low[i])).all(1).any()
    print("taken away:", int(gone.sum()), "of", total, "parts")
    for key, number, first, group in where:
        piece, keep = m.cells[key][number], ~gone[group + first]
        m.cells[key][number] = (piece[0], *(x[keep] for x in piece[1:]))
    for key in list(m.cells):
        m.cells[key] = [p for p in m.cells[key] if len(p[1])]
        if not m.cells[key]:
            del m.cells[key]
    # The barrier: concrete with red and white paint, upright on the road side.
    m.material("CITY_BARRIER", barrier_picture(), rough=0.8, limit=512)
    # Like paint that reflects light: the barrier can be seen at night, also without a lamp.
    paint = m.materials[m.numbers["CITY_BARRIER"]]
    paint["emissiveFactor"], paint["emissiveTexture"] = [0.09] * 3, paint["pbrMetallicRoughness"]["baseColorTexture"]
    along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.r_[route, route[:1]], axis=0), axis=1))]
    along *= round(along[-1] / 8.0) / along[-1]
    for way, edge in zip((-1, 1), edges):
        shape = [(0.0, -0.4), (0.0, CITY_HIGH), (CITY_THICK, CITY_HIGH), (CITY_THICK, -0.4)]
        # Every face gets its own normals, so the edges look sharp.
        for (x0, z0), (x1, z1), v in zip(shape, shape[1:], ((1.0, 0.12), (0.12, 0.0), (0.0, 1.0))):
            rows = np.stack([beside(route, side, z, way * (edge + x)) for x, z in ((x0, z0), (x1, z1))], 1)
            t, uv, n = ribbon(rows, along, v)
            m.add("Solid", "CITY_BARRIER", t, uv, n * way)
    start = int(CITY_START / 2)
    add_start(m, route, CITY_START, max(e[start] for e in edges))
    return route


def barrier_picture():
    """8 m of the barrier: red and white blocks, some dirt, and a dark foot."""
    a = np.empty((128, 512, 3))
    x = np.arange(512)
    a[:] = np.where((x // 128 % 2 == 0)[None, :, None], (188, 22, 24), (232, 232, 228))
    rng = np.random.default_rng(5)
    rough = np.asarray(Image.fromarray((rng.random((16, 64)) * 255).astype(np.uint8)).resize((512, 128), Image.BICUBIC)) / 255.0
    fine = rng.random((128, 512))
    a *= (0.86 + 0.14 * rough + 0.05 * (fine - 0.5))[..., None]
    a *= (1.0 - 0.45 * np.clip((np.arange(128) - 70) / 58.0, 0, 1) ** 1.5)[:, None, None]
    a[:, x % 128 < 2] *= 0.45
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def flat_water(m):
    """Brings the harbour up to just above the big ground plane, which would hide it."""
    number = m.numbers["WATER"]
    for pieces in m.cells.values():
        for piece in pieces:
            if piece[0] == number:
                piece[1][..., 2] = CITY_WATER


def build_motor_city_water(_folder):
    """Only flat_water, on the finished model."""
    m = read_model("motor_city")
    flat_water(m)
    m.save()


def build_motor_city_again(_folder):
    """Only clear_city, for when the download is gone."""
    m = read_model("motor_city")
    write_route("motor_city", clear_city(m, read_route("motor_city")))
    m.save()


def city_blocks(m, route, walls, ground):
    """Concrete blocks wherever a car could leave the route: side streets and open yards."""
    side = rights(route)
    shape = [(-0.32, 0.0), (-0.22, 0.25), (-0.1, 0.45), (-0.08, 0.95), (0.08, 0.95), (0.1, 0.45), (0.22, 0.25), (0.32, 0.0)]
    for way, free in zip((-1, 1), Walls(route, walls).free_width(route)):
        is_open = free > CITY_EDGE + 0.6
        # Close short gaps between two blocks, and start a little before each opening.
        for turn in range(2):
            is_open = is_open | np.roll(is_open, 1) | np.roll(is_open, -1)
        starts = np.where(is_open & ~np.roll(is_open, 1))[0]
        for a in starts:
            n = 1
            while is_open[(a + n) % len(route)] and n < len(route):
                n += 1
            i = (a + np.arange(n)) % len(route)
            rows = np.stack([beside(route[i], side[i], z, way * CITY_EDGE + x) for x, z in shape], 1)
            t, uv, normals = ribbon(rows, np.arange(n) * 0.5, np.linspace(0, 1, len(shape)), closed=False)
            m.add("Solid", "CITY_BLOCKS", t, uv, normals)


CITY_EDGE = 9.0
# Things nearer to the middle of the road than this are taken away.
CITY_CLEAR = 3.4
# The barriers along the street: at most this far from its middle, this thick and this high.
CITY_THICK, CITY_HIGH = 0.4, 1.0
# Things shorter and narrower than this are taken off the street, up to this height above it.
CITY_SMALL, CITY_TALL = 6.0, 4.5
# Low walls may be this long.
CITY_LOW = 25.0


# --- Laps made from a piece of road -----------------------------------------------------

def build_snow_pass(folder):
    """A lap up and down a snowy mountain, with everything from the Snowy Mountain Road."""
    s = Source(folder)
    route = make_route(SNOW_CORNERS, 14)
    write_route("snow_pass", route)
    side = rights(route)
    n = len(route)
    along = np.arange(n) * 2.0
    m = Model("snow_pass", 200.0)
    m.material("SNOWY_ROAD", s.picture("SNOWY_ROAD"))
    m.material("SNOW_ON_ROAD", s.picture("ROAD_SNOW_OVERLAY_TILING"), "BLEND", rough=0.9, limit=2048)
    m.material("ROAD_LINES", s.picture("ROAD_MARKING"), "BLEND", rough=0.9)
    m.material("SNOW_LAND", s.picture("SNOW_FLOOR"))
    m.material("SNOW_BANK", color=(0.9, 0.92, 0.95))
    m.keep_picture("SNOW_ROCK", s.picture("CLIFF"))
    m.material("SNOW_TREES", s.picture("BACKGROUND_TREES"), "MASK", limit=2048)
    m.material("SNOW_POLES", s.picture("ROAD_POLE"), rough=0.7)
    m.material("MOUNTAIN", s.picture("MOUNTAIN"), limit=2048)

    # The road: its picture has snow at both edges.
    across = np.linspace(-5.75, 5.75, 9)
    rows = np.stack([beside(route, side, 0.0, x) for x in across], 1)
    v = np.arange(n + 1) * 2.0 / 11.5
    v *= round(v[-1]) / v[-1]
    t, uv, w = ribbon(rows, v, np.linspace(0.0, 1.0, 9))
    m.add("Road", "SNOWY_ROAD", t, uv, w)
    rows = np.stack([beside(route, side, 0.012, x) for x in np.linspace(-5.2, 5.2, 5)], 1)
    v = np.arange(n + 1) * 2.0 / 41.6
    v *= round(v[-1]) / v[-1]
    t, uv, w = ribbon(rows, v, np.linspace(0.02, 0.98, 5))
    m.add("Decal", "SNOW_ON_ROAD", t, uv, w)
    # Dashes in the middle. Their picture is in the lower left corner.
    for i in range(0, n - 3, 6):
        rows = np.stack([beside(route[i:i + 3], side[i:i + 3], 0.016, x) for x in (-0.09, 0.09)], 1)
        t, uv, w = ribbon(rows, np.linspace(0.03, 0.37, 3), [0.945, 0.957], closed=False)
        m.add("Decal", "ROAD_LINES", t, uv, w)

    def hills(x, y, far):
        wild = noise(x / 210.0, y / 210.0, 3)
        steep = noise(x / 45.0, y / 45.0, 5)
        return (ease(far / 45.0) * (4.0 + 12.0 * wild + 13.0 * steep) + ease((far - 60) / 260.0) * (75.0 + 80.0 * wild)
                + ease(far / 10.0) * 0.5 * noise(x / 9.0, y / 9.0, 8))

    flat = 14.0
    land = Land(route, flat, hills)
    # Snow banks from the plough, with land outside.
    bumps = [soften(np.random.default_rng(4 + k).random(n), 3) - 0.5 for k in range(4)]
    for way, b in ((-1, bumps[:2]), (1, bumps[2:])):
        profile = [(5.6, 0.004), (6.6, 0.03), (7.1, 0.06), (7.35, 0.85), (7.8, 1.2), (8.7, 1.25), (9.8, 0.75), (11.5, 0.2)]
        lines = []
        for x, z in profile:
            high = z * (1 + (0.9 * b[0] if z > 0.5 else 0))
            shift = x + (0.5 * b[1] if z > 0.5 else 0)
            lines.append(np.stack([route[:, 0] + way * side[:, 0] * shift, route[:, 1] + way * side[:, 1] * shift, route[:, 2] + high], -1))
        for x, sink in ((13.5, 0.05), (18.0, 0.8)):
            line = beside(route, side, 0.0, way * x)
            line[:, 2] = land.at(line[:, 0], line[:, 1])[0] - sink
            lines.append(line)
        rows = np.stack(lines if way > 0 else lines[::-1], 1)
        t, uv, w = ribbon(rows, np.arange(n + 1) * 0.5, np.linspace(0, 4, rows.shape[1]))
        m.add("Ground", "SNOW_BANK", t, t[..., :2] / 4.0, w)
    t, w = land.grid(5.0, 330.0)
    m.add("Ground", "SNOW_LAND", t, t[..., :2] / 4.0, w)

    # Reflector poles on the banks.
    pole = s.parts["ROAD_POLE"]
    first = loose_parts(pole[0]) == 0
    shape, pole_uv = pole[0][first], pole[2][first]
    shape = (shape - np.r_[shape.reshape(-1, 3)[:, :2].mean(0), shape[..., 2].min()]) * 1.35
    for i in range(0, n, 11):
        for way in (-1, 1):
            spot = beside(route[i:i + 1], side[i:i + 1], 0.95, way * 8.3)[0]
            m.add("Decor", "SNOW_POLES", place(shape, spot, side[i]), pole_uv)

    snow_trees(m, s, land, route)
    # The real mountain from the model stands around the lap.
    t, _, uv = s.parts["MOUNTAIN"]
    middle = t.reshape(-1, 3).mean(0)
    centre = route.mean(0)
    for angle, far, size in ((0.4, 880, 1.7), (2.5, 860, 1.6), (4.5, 840, 1.8)):
        c, d = np.cos(angle), np.sin(angle)
        q = (t - middle) * size
        q = np.stack([q[..., 0] * c - q[..., 1] * d, q[..., 0] * d + q[..., 1] * c, q[..., 2]], -1)
        m.add("Decor", "MOUNTAIN", q + [centre[0] + c * far, centre[1] + d * far, 95.0], uv)
    add_start(m, route, SNOW_START, 5.6)
    m.save()


SNOW_START = 60.0
# x, y and height of the corners of the lap.
SNOW_CORNERS = [
    (0, 0, 0), (150, 0, 0), (300, 10, 1), (420, 45, 4), (490, 130, 9), (450, 225, 14), (340, 245, 18),
    (235, 235, 22), (172, 290, 26), (215, 355, 30), (330, 360, 34), (440, 370, 38), (530, 430, 42), (505, 525, 45),
    (400, 555, 46), (290, 520, 45), (190, 545, 43), (90, 560, 40), (0, 510, 36), (-30, 420, 31), (25, 340, 27),
    (50, 265, 22), (0, 200, 17), (-95, 185, 13), (-165, 125, 8), (-155, 45, 3), (-90, 5, 0),
]


def picture_boxes(picture, low, high):
    """The boxes around the separate things in the clear picture, between two heights."""
    alpha = np.asarray(picture.convert("RGBA"))[..., 3] > 60
    alpha = alpha[low:high]
    columns = alpha.any(0)
    edges = np.where(np.diff(np.r_[0, columns.astype(int), 0]))[0].reshape(-1, 2)
    boxes = []
    for a, b in edges:
        rows = np.where(alpha[:, a:b].any(1))[0]
        if b - a > 24:
            boxes.append((a, low + rows[0], b, low + rows[-1] + 1))
    return boxes


def scatter(land, route, count, least, most, seed, steepest=0.9):
    """Places on the land for trees: in groups, and thinner far away."""
    r = np.random.default_rng(seed)
    low, high = route[:, :2].min(0) - most, route[:, :2].max(0) + most
    p = r.uniform(low, high, (count * 12, 2))
    p = p[r.random(len(p)) < 0.5 + 0.9 * noise(p[:, 0] / 60, p[:, 1] / 60, seed)]
    z, near = land.at(p[:, 0], p[:, 1])
    dx, dy = land.at(p[:, 0] + 2, p[:, 1])[0] - z, land.at(p[:, 0], p[:, 1] + 2)[0] - z
    keep = (near > least) & (near < most) & (np.hypot(dx, dy) / 2 < steepest) & (r.random(len(p)) < np.exp(-near / (most * 0.6)) + 0.1)
    p, z = p[keep][:count], z[keep][:count]
    return np.c_[p, z - 0.3], r


def snow_trees(m, s, land, route):
    picture = s.picture("BACKGROUND_TREES")
    size = picture.width
    # The trees are upside down in the picture. The two lowest rows are snowy firs.
    firs = picture_boxes(picture, int(size * 0.875), size) + picture_boxes(picture, int(size * 0.755), int(size * 0.873))
    spots, r = scatter(land, route, 5200, 17.0, 330.0, 6)
    pick = np.array(firs)[r.integers(0, len(firs), len(spots))] / size
    tall = r.uniform(7.0, 17.0, len(spots))
    wide = tall * (pick[:, 2] - pick[:, 0]) / (pick[:, 3] - pick[:, 1])
    rects = np.stack([pick[:, 0], pick[:, 3], pick[:, 2], pick[:, 1]], -1)
    t, uv = crossed(spots, tall, wide, rects, r.uniform(0, 3, len(spots)))
    m.add("Decor", "SNOW_TREES", t, uv)


def build_highway(folder):
    """A lap on an American highway: two lanes each way with grass between, from the piece of
    highway. The race uses the right side."""
    s = Source(folder)
    line = make_route(HIGHWAY_CORNERS, 40)
    side = rights(line)
    n = len(line)
    route = beside(line, side, 0.0, HIGHWAY_MIDDLE)
    write_route("highway", route)
    m = Model("highway", 200.0)
    road = s.picture("road_road_0016_01_tiled")
    m.material("HIGHWAY_ROAD", road, limit=2048)
    # The model's grass is brown earth. Mixed with green it matches the rest of the game.
    earth = np.asarray(s.picture("Grass_Basecolor").convert("RGB").resize((1024, 1024), Image.LANCZOS)).astype(float)
    grey = earth.mean(-1, keepdims=True) / earth.mean()
    m.material("GRASS_BANK", Image.fromarray(np.clip(grey * np.array([92, 112, 52]), 0, 255).astype(np.uint8)))
    m.material("HIGHWAY_RAIL", color=(0.55, 0.56, 0.57), rough=0.5, metal=0.5)
    m.material("SIGN_45", s.picture("SpeedLimit"), rough=0.5)
    m.material("SIGN_METAL", s.picture("MetalGreen"), rough=0.6, metal=0.3)
    m.material("BRIDGE_CONCRETE", Image.open(f"{ROOT}/assets/scenery/textures/concrete.jpg"))
    for kind in ("linden", "birch", "spruce"):
        m.material("trees_home_" + kind, Image.open(f"{ROOT}/assets/scenery/textures/{kind}_far.png"), "MASK")

    half = HIGHWAY_WIDTH / 2
    v = np.arange(n + 1) * 2.0 / (HIGHWAY_WIDTH * 2)
    v *= round(v[-1]) / v[-1]
    for middle in (-HIGHWAY_MIDDLE, HIGHWAY_MIDDLE):
        rows = np.stack([beside(line, side, 0.0, middle + x) for x in np.linspace(-half, half, 7)], 1)
        t, uv, w = ribbon(rows, v, np.linspace(0, 1, 7))
        m.add("Road", "HIGHWAY_ROAD", t, uv, w)

    crossings = [int(n * share) for share in HIGHWAY_BRIDGES]

    def hills(x, y, far):
        wild = noise(x / 320.0, y / 320.0, 12)
        height = ease(far / 26.0) * (3.5 + 5.0 * wild) + ease((far - 40) / 260.0) * (26.0 + 34.0 * wild) + ease(far / 9.0) * 0.35 * noise(x / 14.0, y / 14.0, 2)
        for i in crossings:
            d = np.stack([x, y], -1) - line[i, :2]
            f = np.array([-side[i, 1], side[i, 0]])
            a, b = np.abs(d @ f), np.abs(d @ side[i])
            share = (1 - ease((a - 7.0) / 16.0)) * ease((b - 25.0) / 9.0) * (1 - ease((b - 60) / 70.0))
            height = height * (1 - share) + 7.6 * share
        return height

    flat = 24.0
    land = Land(line, flat, hills)
    edge = HIGHWAY_MIDDLE + half
    inner = HIGHWAY_MIDDLE - half
    rows = np.stack([beside(line, side, z, x) for x, z in ((-inner, 0.0), (-inner + 0.8, -0.06), (-1.2, -0.45), (1.2, -0.45), (inner - 0.8, -0.06), (inner, 0.0))], 1)
    t, uv, w = ribbon(rows, np.zeros(n + 1), np.zeros(6))
    m.add("Ground", "GRASS_BANK", t, t[..., :2] / 5.0, w)
    for way in (-1, 1):
        lines = [beside(line, side, z, way * x) for x, z in ((edge, 0.0), (edge + 1.0, -0.05), (edge + 2.5, -0.12), (edge + 4.5, 0.0))]
        for x, sink in ((flat, 0.05), (flat + 6.0, 1.0)):
            row = beside(line, side, 0.0, way * x)
            row[:, 2] = land.at(row[:, 0], row[:, 1])[0] - sink
            lines.append(row)
        rows = np.stack(lines if way > 0 else lines[::-1], 1)
        t, uv, w = ribbon(rows, np.zeros(n + 1), np.zeros(rows.shape[1]))
        m.add("Ground", "GRASS_BANK", t, t[..., :2] / 5.0, w)
    t, w = land.grid(8.0, 330.0)
    m.add("Ground", "GRASS_BANK", t, t[..., :2] / 5.0, w)

    # Guard rails on posts, on both sides of each road.
    rail = [(0.0, 0.40), (0.08, 0.46), (0.08, 0.52), (0.01, 0.58), (0.08, 0.64), (0.08, 0.70), (0.0, 0.76)]
    post = box((-0.06, -0.06, -0.8), (0.06, 0.06, 0.72))
    for x, way in ((-edge - 1.6, 1), (-inner + 1.1, -1), (inner - 1.1, 1), (edge + 1.6, -1)):
        rows = np.stack([beside(line, side, z - 0.06, x + way * y) for y, z in (rail if way > 0 else rail[::-1])], 1)
        t, uv, w = ribbon(rows, np.arange(n + 1) * 0.6, np.linspace(0, 0.4, 7))
        m.add("Solid", "HIGHWAY_RAIL", t, uv, w)
        for i in range(0, n, 2):
            q = place(post, beside(line[i:i + 1], side[i:i + 1], 0.0, x - way * 0.08)[0], side[i])
            m.add("Decor", "HIGHWAY_RAIL", q, q[..., 1:] * 0.5)

    highway_signs(m, s, line, side, edge)
    for i in crossings:
        highway_bridge(m, line[i], side[i], road)
    for number, (kind, count, tall) in enumerate((("linden", 1500, (8, 14)), ("birch", 700, (8, 13)), ("spruce", 1300, (9, 18)))):
        boxes = picture_boxes(Image.open(f"{ROOT}/assets/scenery/textures/{kind}_far.png"), 0, 100000)
        spots, r = scatter(land, line, count, flat + 6.0, 330.0, 21 + number)
        for i in crossings:
            spots = spots[np.hypot(*(spots[:, :2] - line[i, :2]).T) > 95]
        size = Image.open(f"{ROOT}/assets/scenery/textures/{kind}_far.png").size
        pick = np.array(boxes, float)[r.integers(0, len(boxes), len(spots))] / [size[0], size[1], size[0], size[1]]
        height = r.uniform(*tall, len(spots))
        wide = height * (pick[:, 2] - pick[:, 0]) * size[0] / ((pick[:, 3] - pick[:, 1]) * size[1])
        t, uv = crossed(spots, height, wide, pick, r.uniform(0, 3, len(spots)))
        m.add("Decor", "trees_home_" + kind, t, uv)
    add_start(m, route, HIGHWAY_START, half + 0.4, 6.4)
    m.save()


HIGHWAY_START = 120.0
HIGHWAY_WIDTH = 11.0
# From the middle of the grass between the two roads to the middle of each road.
HIGHWAY_MIDDLE = 10.0
HIGHWAY_BRIDGES = (0.17, 0.62)
HIGHWAY_CORNERS = [
    (0, 0, 0), (300, 0, 0), (600, 20, 3), (850, 120, 8), (960, 330, 12), (890, 560, 10), (690, 690, 6), (450, 670, 4),
    (240, 720, 8), (80, 870, 14), (-150, 930, 18), (-390, 820, 14), (-470, 590, 8), (-370, 390, 4), (-440, 190, 2), (-310, 30, 0),
]


def highway_signs(m, s, line, side, edge):
    """The speed signs of the model, a few hundred metres apart on the right of each road."""
    corner = np.array([-72.5, -335.0])
    pieces = []
    for old, new in (("SpeedLimit", "SIGN_45"), ("Metal20-basecolor", "SIGN_METAL"), ("MetalGreen", "SIGN_METAL")):
        t, _, uv = s.parts[old]
        near = np.linalg.norm(t.mean(1)[:, :2] - corner, axis=1) < 25
        pieces.append((new, t[near], uv[near]))
    everything = np.concatenate([p[1].reshape(-1, 3) for p in pieces])
    foot = np.r_[everything[:, :2].mean(0), everything[:, 2].min()]
    front = pieces[0][1]
    way = face_normals(front)
    size = np.linalg.norm(np.cross(front[:, 1] - front[:, 0], front[:, 2] - front[:, 0]), axis=1)
    way = way[size.argmax(), :2]
    way /= np.linalg.norm(way)
    scale = 3.0 / np.ptp(everything[:, 2])
    for i in range(90, len(line) - 40, 260):
        for x, looks in ((edge + 2.6, -1), (-edge - 2.6, 1)):
            # Turned so that its front looks at the cars that come towards it.
            f = looks * np.array([-side[i, 1], side[i, 0]])
            c, d = way @ f, way[0] * f[1] - way[1] * f[0]
            spot = beside(line[i:i + 1], side[i:i + 1], -0.25, x)[0]
            for name, t, uv in pieces:
                q = (t - foot) * scale
                q = np.stack([q[..., 0] * c - q[..., 1] * d, q[..., 0] * d + q[..., 1] * c, q[..., 2]], -1) + spot
                m.add("Decor", name, q, uv)


def highway_bridge(m, spot, right, road):
    """A road that crosses over the highway."""
    low, high, long = 6.3, 7.6, 40.0
    parts = [box((-long, -5.5, low), (long, 5.5, high)), box((-long, -5.8, high - 0.5), (long, -5.4, high + 0.9)), box((-long, 5.4, high - 0.5), (long, 5.8, high + 0.9))]
    for y in (-3.6, 0.0, 3.6):
        parts.append(box((-0.45, y - 0.45, -1.0), (0.45, y + 0.45, low)))
    for x in (-23.0, 23.0):
        parts.append(box((x - 0.5, -5.5, -1.0), (x + 0.5, 5.5, low)))
    t = place(np.concatenate(parts), spot, right)
    m.add("Solid", "BRIDGE_CONCRETE", t, wall_uv(t, 4.0))
    rows = np.array([[(x, y, high + 0.02) for y in (-5.4, 5.4)] for x in (-long, long)], float)
    t, uv, w = ribbon(rows, [0, 2 * long / 22.0], [0, 1], closed=False)
    if w.mean(axis=(0, 1))[2] < 0:
        t, uv = t[:, ::-1], uv[:, ::-1]
    m.add("Decor", "HIGHWAY_ROAD", place(t, spot, right), uv)


if __name__ == "__main__":
    {"motegi": build_motegi, "motor_city": build_motor_city, "snow_pass": build_snow_pass, "highway": build_highway,
     "motor_city_again": build_motor_city_again, "motor_city_water": build_motor_city_water}[sys.argv[1]](sys.argv[2])
