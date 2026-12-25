"""Builds the scenery of the home circuit: trees, hedges, houses, a grandstand, the pit
building, a start gantry and advertising boards. Run it from the project folder with:

    blender -b --python tools/build_scenery.py

It writes assets/scenery/trees.glb, assets/scenery/buildings.glb and the pictures of the
far trees. The materials only have names here: home_scenery.gd takes the real ones from
materials/scenery/. Buildings look towards +Z, in metres, with the ground at 0.
"""
import math
import os
import random
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/scenery")
TO_BLENDER = Matrix.Rotation(math.radians(90), 4, "X")


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Part:
    """Collects faces with a material and UV, and makes one object of them."""

    def __init__(self):
        self.verts, self.faces, self.uvs, self.mats, self.normals = [], [], [], [], []

    def face(self, points, uvs, mat, normals=None):
        first = len(self.verts)
        self.verts += [Vector(p) for p in points]
        self.faces.append(range(first, first + len(points)))
        self.uvs.append(uvs)
        self.mats.append(mat)
        if normals is None:
            n = (self.verts[first + 1] - self.verts[first]).cross(self.verts[first + 2] - self.verts[first])
            normals = [n.normalized()] * len(points)
        self.normals += normals

    def quad(self, a, b, c, d, mat, scale=1.0, uv=None):
        """Counted against the clock, seen from the front. The UV is in metres / scale."""
        a, b, c, d = map(Vector, (a, b, c, d))
        if uv is None:
            w, h = (b - a).length / scale, (d - a).length / scale
            u0, v0 = (a.x + a.z) / scale, a.y / scale
            uv = [(u0, v0), (u0 + w, v0), (u0 + w, v0 + h), (u0, v0 + h)]
        self.face((a, b, c, d), uv, mat)

    def box(self, low, high, mat, scale=1.0):
        x0, y0, z0 = low
        x1, y1, z1 = high
        self.quad((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1), mat, scale)
        self.quad((x1, y0, z0), (x0, y0, z0), (x0, y1, z0), (x1, y1, z0), mat, scale)
        self.quad((x1, y0, z1), (x1, y0, z0), (x1, y1, z0), (x1, y1, z1), mat, scale)
        self.quad((x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0), mat, scale)
        self.quad((x0, y1, z1), (x1, y1, z1), (x1, y1, z0), (x0, y1, z0), mat, scale)
        self.quad((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1), mat, scale)

    def tube(self, a, b, ra, rb, mat, sides=6, scale=1.0, v0=0.0):
        a, b = Vector(a), Vector(b)
        way = (b - a).normalized()
        across = way.orthogonal().normalized()
        up = way.cross(across)
        ring = [across * math.cos(k * math.tau / sides) + up * math.sin(k * math.tau / sides) for k in range(sides)]
        long = (b - a).length / scale
        for k in range(sides):
            m, n = ring[k], ring[(k + 1) % sides]
            self.face((a + m * ra, a + n * ra, b + n * rb, b + m * rb),
                      [(k / sides, v0), ((k + 1) / sides, v0), ((k + 1) / sides, v0 + long), (k / sides, v0 + long)],
                      mat, [m, n, n, m])

    def make(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([TO_BLENDER @ v for v in self.verts], [], [list(f) for f in self.faces])
        names = sorted(set(self.mats))
        for n in names:
            mesh.materials.append(material(n))
        layer = mesh.uv_layers.new(name="UVMap")
        for poly, uvs, mat in zip(mesh.polygons, self.uvs, self.mats):
            poly.material_index = names.index(mat)
            poly.use_smooth = True
            for loop, uv in zip(poly.loop_indices, uvs):
                layer.data[loop].uv = uv
        turn = TO_BLENDER.to_3x3()
        mesh.normals_split_custom_set_from_vertices([(turn @ n).normalized() for n in self.normals])
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        print("P", name, sum(len(f) - 2 for f in self.faces))
        return obj


# ---------------------------------------------------------------- trees

def card(part, root, way, size, mat, crown, turn):
    """A flat twig full of leaves, lit like a piece of the round crown."""
    way = way.normalized()
    side = way.orthogonal().normalized()
    side = Matrix.Rotation(turn, 3, way) @ side
    a, b = root - side * size / 2, root + side * size / 2
    c, d = b + way * size, a + way * size
    points = (a, b, c, d)
    normals = [((p - crown).normalized() + Vector((0, 0.45, 0))).normalized() for p in points]
    part.face(points, [(0, 0), (1, 0), (1, 1), (0, 1)], mat, normals)


def broadleaf(name, seed, height, wide, low, leaf, cards, size, lod):
    """Branches grow from the trunk to the skin of an egg-shaped crown. low = its bottom."""
    r = random.Random(seed)
    part = Part()
    middle = Vector((0, (low + height) / 2, 0))
    egg = Vector((wide / 2, (height - low) / 2, wide / 2))

    def on_crown(way, share):
        lump = 1 + 0.16 * math.sin(way.x * 4 + seed) + 0.12 * math.sin(way.y * 6 + way.z * 5)
        return middle + Vector((way.x * egg.x, way.y * egg.y, way.z * egg.z)) * share * lump

    lean = Vector((r.gauss(0, 0.02), 0, r.gauss(0, 0.02)))
    trunk = lambda y: Vector((lean.x * y + 0.05 * math.sin(y), y, lean.z * y + 0.05 * math.cos(y * 1.3) - 0.05))
    thick = height * 0.019
    steps = 7 if lod == 0 else 3
    top = height * 0.86
    for k in range(steps):
        a, b = -0.2 + (top + 0.2) * k / steps, -0.2 + (top + 0.2) * (k + 1) / steps
        flare = 1.35 if k == 0 else 1.0
        part.tube(trunk(a), trunk(b), thick * (1 - 0.9 * k / steps) * flare, thick * (1 - 0.9 * (k + 1) / steps), "bark", 8 if lod == 0 else 4, 1.6, a / 1.6)
    ends = []
    main = 17
    for i in range(main):
        t = (i + 0.5) / main
        angle = i * 2.39996 + r.uniform(-0.3, 0.3)
        y = -0.82 + 1.75 * t
        flat = math.sqrt(max(0.0, 1 - y * y * 0.92))
        way = Vector((math.cos(angle) * flat, y, math.sin(angle) * flat)).normalized()
        end = on_crown(way, 0.74)
        start = trunk(max(low * 0.8, min(top * 0.93, end.y - (end - Vector((0, end.y, 0))).length * 0.75)))
        bend = start.lerp(end, 0.5) + Vector((0, -0.25, 0))
        if lod == 0:
            part.tube(start, bend, thick * 0.42, thick * 0.27, "bark", 5, 1.6)
            part.tube(bend, end, thick * 0.27, thick * 0.1, "bark", 4, 1.6)
        elif i % 2 == 0:
            part.tube(start, end, thick * 0.4, thick * 0.12, "bark", 3, 1.6)
        ends += [(end, 1.0), (bend.lerp(end, 0.45), 0.8)]
        for _ in range(3):
            turn = Vector((r.gauss(0, 0.42), r.gauss(0, 0.32), r.gauss(0, 0.42)))
            tip = on_crown((way + turn).normalized(), r.uniform(0.76, 0.95))
            if lod == 0:
                part.tube(bend.lerp(end, r.uniform(0.3, 0.9)), tip, thick * 0.13, thick * 0.05, "bark", 3, 1.6)
            ends.append((tip, 1.1))
    for i in range(cards):
        p, big = ends[i % len(ends)]
        p = p + Vector((r.gauss(0, 0.4), r.gauss(0, 0.32), r.gauss(0, 0.4)))
        out = (p - middle).normalized()
        way = out + Vector((r.gauss(0, 0.5), r.gauss(0.15, 0.4), r.gauss(0, 0.5)))
        long = size * big * r.uniform(0.75, 1.2)
        card(part, p - way.normalized() * long * 0.45, way, long, leaf, middle, r.uniform(0, math.tau))
    return part.make("%s_%d" % (name, lod))


def spruce(name, seed, height, lod):
    r = random.Random(seed)
    part = Part()
    part.tube((0, -0.2, 0), (0, height * 0.95, 0), height * 0.015, 0.06, "bark", 7 if lod == 0 else 4, 1.6)
    # A dark core, so you do not look through the tree.
    part.tube((0, height * 0.1, 0), (0, height * 0.94, 0), height * 0.115, 0.05, "hedge_inside", 9 if lod == 0 else 6, 1.6)
    rings = 32 if lod == 0 else 18
    for i in range(rings):
        t = i / (rings - 1)
        y = height * (0.1 + 0.87 * (1 - (1 - t) ** 1.3))
        reach = height * 0.215 * (1 - t) + 0.42
        count = max(4, int((10 if lod == 0 else 6) * (1 - 0.5 * t)))
        for k in range(count):
            angle = (k + r.uniform(-0.3, 0.3)) * math.tau / count + i * 1.3
            out = Vector((math.cos(angle), 0, math.sin(angle)))
            side = Vector((-out.z, 0, out.x))
            far = reach * r.uniform(0.75, 1.15)
            way = (out + Vector((0, -0.5 + 0.95 * t + r.uniform(-0.12, 0.12), 0))).normalized()
            a = Vector((0, y, 0))
            # Two crossed twigs, so a branch is thick from every side.
            for tilt in ((0.55, -0.75) if lod == 0 else (r.choice((0.6, -0.6)),)):
                s2 = Matrix.Rotation(tilt, 3, way) @ side
                wide = far * (0.8 if lod == 0 else 1.0)
                points = (a - s2 * wide / 2, a + s2 * wide / 2, a + s2 * wide / 2 + way * far, a - s2 * wide / 2 + way * far)
                normals = [(out * 0.8 + Vector((0, 0.6, 0)) + side * s).normalized() for s in (-0.3, 0.3, 0.35, -0.35)]
                part.face(points, [(0, 0), (1, 0), (1, 1), (0, 1)], "needles", normals)
    return part.make("%s_%d" % (name, lod))


def hedge():
    r = random.Random(9)
    part = Part()
    part.box((-2, 0, -0.32), (2, 1.02, 0.32), "hedge_inside", 1.0)
    for i in range(190):
        face = r.random()
        x = r.uniform(-2, 2)
        if face < 0.42:
            p, way = Vector((x, r.uniform(0.0, 0.95), 0.27)), Vector((0, 0.8, 0.6))
        elif face < 0.7:
            p, way = Vector((x, r.uniform(0.0, 0.95), -0.27)), Vector((0, 0.8, -0.6))
        else:
            p, way = Vector((x, 0.9, r.uniform(-0.3, 0.3))), Vector((0, 1, 0))
        way = way + Vector((r.gauss(0, 0.4), r.gauss(0, 0.2), r.gauss(0, 0.25)))
        card(part, p, way, r.uniform(0.35, 0.5), "leaves_linden", Vector((p.x, 0.35, 0)), r.uniform(-0.6, 0.6) if face < 0.7 else r.uniform(0, 6))
    return part.make("Hedge_0")


# ---------------------------------------------------------------- buildings

def wall(part, origin, right, width, height, holes, mat, scale, glass="window", frame="frame_white", deep=0.16):
    """A wall with real openings. holes: (x, y, width, height, kind)."""
    o, r = Vector(origin), Vector(right)
    up = Vector((0, 1, 0))
    out = r.cross(up)
    at = lambda x, y, z=0.0: o + r * x + up * y + out * z
    xs = sorted({0.0, width, *[h[0] for h in holes], *[h[0] + h[2] for h in holes]})
    ys = sorted({0.0, height, *[h[1] for h in holes], *[h[1] + h[3] for h in holes]})
    for x0, x1 in zip(xs, xs[1:]):
        for y0, y1 in zip(ys, ys[1:]):
            mx, my = (x0 + x1) / 2, (y0 + y1) / 2
            if any(h[0] < mx < h[0] + h[2] and h[1] < my < h[1] + h[3] for h in holes):
                continue
            part.quad(at(x0, y0), at(x1, y0), at(x1, y1), at(x0, y1), mat, scale,
                      [(x / scale, y / scale) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))])
    for x, y, w, h, kind in holes:
        x1, y1 = x + w, y + h
        d = -deep
        part.quad(at(x, y), at(x, y, d), at(x, y1, d), at(x, y1), mat, scale)
        part.quad(at(x1, y, d), at(x1, y), at(x1, y1), at(x1, y1, d), mat, scale)
        part.quad(at(x, y1, d), at(x1, y1, d), at(x1, y1), at(x, y1), mat, scale)
        part.quad(at(x, y), at(x1, y), at(x1, y, d), at(x, y, d), mat, scale)
        fill = {"window": glass, "door": "door", "gate": "gate"}[kind]
        part.quad(at(x, y, d), at(x1, y, d), at(x1, y1, d), at(x, y1, d), fill, 1.0, [(0, 0), (w, 0), (w, h), (0, h)])
        if kind != "window":
            continue
        f, z = 0.06, d + 0.045
        bars = [(x, y, x1, y + f), (x, y1 - f, x1, y1), (x, y, x + f, y1), (x1 - f, y, x1, y1)]
        panes = max(1, round(w / 0.75))
        bars += [(x + w * k / panes - f / 2, y, x + w * k / panes + f / 2, y1) for k in range(1, panes)]
        for a, b, c, e in bars:
            part.quad(at(a, b, z), at(c, b, z), at(c, e, z), at(a, e, z), frame, 1.0)
        # The window sill.
        for p in (((x - 0.06, y - 0.05), (x1 + 0.06, y)),):
            (a, b), (c, e) = p
            part.quad(at(a, b, 0.07), at(c, b, 0.07), at(c, e, 0.07), at(a, e, 0.07), "concrete", 2.0)
            part.quad(at(a, e, 0.07), at(c, e, 0.07), at(c, e, d), at(a, e, d), "concrete", 2.0)


def windows(width, floors, first, step, w, h, spacing, door=None):
    holes = []
    count = max(1, int((width - 1.2) / spacing))
    start = (width - (count - 1) * spacing) / 2
    for f in range(floors):
        for k in range(count):
            x = start + k * spacing - w / 2
            if f == 0 and door == k:
                holes.append((x + w / 2 - 0.55, 0.05, 1.1, 2.15, "door"))
            else:
                holes.append((x, first + f * step, w, h, "window"))
    return holes


def shell(part, width, depth, height, front, back, sides, mat, scale):
    w, d = width / 2, depth / 2
    wall(part, (-w, 0, d), (1, 0, 0), width, height, front, mat, scale)
    wall(part, (w, 0, -d), (-1, 0, 0), width, height, back, mat, scale)
    wall(part, (w, 0, d), (0, 0, -1), depth, height, sides, mat, scale)
    wall(part, (-w, 0, -d), (0, 0, 1), depth, height, sides, mat, scale)
    part.box((-w - 0.04, 0, -d - 0.04), (w + 0.04, 0.35, d + 0.04), "concrete", 2.0)


def gable(part, width, depth, y, rise, mat, scale, over=0.45):
    """A roof along X, with walls under its ends, gutters and a chimney."""
    w, d = width / 2, depth / 2
    slope = rise / d
    for s in (1, -1):
        a, b = Vector((-w - over, y - over * slope, s * (d + over))), Vector((w + over, y - over * slope, s * (d + over)))
        c, e = Vector((w + over, y + rise, 0)), Vector((-w - over, y + rise, 0))
        if s < 0:
            a, b, c, e = b, a, e, c
        long = (c - b).length / 3.0
        far = (b - a).length / 3.0
        part.quad(a, b, c, e, "tiles", 1.0, [(0, 0), (far, 0), (far, long), (0, long)])
        low = Vector((0, -0.12, 0))
        part.quad(b + low, a + low, e + low, c + low, "wood", 1.0)
        part.quad(a + low, b + low, b, a, "wood", 1.0)
        part.box((-w - over, a.y - 0.1, min(a.z, a.z + s * 0.12)), (w + over, a.y + 0.02, max(a.z, a.z + s * 0.12)), "metal", 1.0)
        x = s * w
        p = [(x, y, d), (x, y, -d), (x, y + rise, 0)] if s > 0 else [(x, y, -d), (x, y, d), (x, y + rise, 0)]
        part.face(p, [(q[2] / scale, q[1] / scale) for q in p], mat)
        for q0, q1 in ((d + over, 0), (-d - over, 0)):
            y0, y1 = y - over * slope, y + rise
            x2 = s * (w + over)
            pts = [(x2, y0 - 0.12, q0), (x2, y1 - 0.12, q1), (x2, y1 + 0.02, q1), (x2, y0 + 0.02, q0)]
            if (q0 > 0) == (s < 0):
                pts.reverse()
            part.face(pts, [(0, 0), (1, 0), (1, 0.1), (0, 0.1)], "wood")
    part.box((w * 0.45, y + rise * 0.3, -0.4), (w * 0.45 + 0.6, y + rise + 0.75, 0.25), "bricks", 2.0)
    part.box((w * 0.45 - 0.05, y + rise + 0.75, -0.45), (w * 0.45 + 0.65, y + rise + 0.83, 0.3), "concrete", 2.0)


def house(name, width, depth, floors, mat, scale, rise, spacing):
    part = Part()
    height = 0.4 + floors * 2.8
    size = (1.15, 1.35)
    shell(part, width, depth, height, windows(width, floors, 1.15, 2.8, *size, spacing, door=1),
          windows(width, floors, 1.15, 2.8, *size, spacing), windows(depth, floors, 1.15, 2.8, *size, spacing * 1.25), mat, scale)
    gable(part, width, depth, height, rise, mat, scale)
    part.make(name)


def flats(name, width, depth, floors):
    part = Part()
    height = 0.5 + floors * 2.9 + 0.7
    shell(part, width, depth, height, windows(width, floors, 1.2, 2.9, 1.6, 1.5, 3.2, door=3),
          windows(width, floors, 1.2, 2.9, 1.3, 1.4, 3.2), windows(depth, floors, 1.2, 2.9, 1.2, 1.4, 4.0), "plaster", 3.0)
    w, d = width / 2, depth / 2
    part.quad((-w, height - 0.35, d), (w, height - 0.35, d), (w, height - 0.35, -d), (-w, height - 0.35, -d), "concrete", 3.0)
    part.box((-w - 0.1, height, d - 0.2), (w + 0.1, height + 0.08, d + 0.1), "metal")
    part.box((-w - 0.1, height, -d - 0.1), (w + 0.1, height + 0.08, -d + 0.2), "metal")
    part.box((-w - 0.1, height, -d), (-w + 0.2, height + 0.08, d), "metal")
    part.box((w - 0.2, height, -d), (w + 0.1, height + 0.08, d), "metal")
    part.box((-2, height - 0.35, -2), (1.5, height + 1.7, 1.5), "plaster", 3.0)
    count = int((width - 1.2) / 3.2)
    start = -(count - 1) * 3.2 / 2
    for f in range(1, floors):
        for k in range(0, count, 2):
            x, y = start + k * 3.2, 0.5 + f * 2.9
            part.box((x - 1.45, y - 0.16, d), (x + 1.45, y, d + 1.35), "concrete", 2.0)
            for a, b in (((x - 1.42, d + 1.32), (x + 1.42, d + 1.32)), ((x - 1.42, d), (x - 1.42, d + 1.32)), ((x + 1.42, d), (x + 1.42, d + 1.32))):
                part.tube((a[0], y + 1.0, a[1]), (b[0], y + 1.0, b[1]), 0.025, 0.025, "metal", 5)
                n = int(math.dist(a, b) / 0.16)
                for i in range(n + 1):
                    t = i / n
                    q = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                    part.tube((q[0], y, q[1]), (q[0], y + 1.0, q[1]), 0.01, 0.01, "metal", 3)
    part.make(name)


def pits(name):
    part = Part()
    width, depth, bays = 42.0, 10.0, 8
    wide = width / bays
    front = [(k * wide + 0.6, 0.05, wide - 1.2, 3.3, "gate") for k in range(bays)]
    front += [(k * wide + 0.35, 4.7, wide - 0.7, 1.9, "window") for k in range(bays)]
    sides = [(1.5, 4.7, 3, 1.7, "window"), (5.5, 4.7, 3, 1.7, "window")]
    shell(part, width, depth, 7.4, front, [(k * wide + 1.6, 4.7, 2, 1.5, "window") for k in range(bays)], sides, "plaster", 3.0)
    w, d = width / 2, depth / 2
    part.box((-w - 0.6, 7.4, -d - 0.6), (w + 0.6, 7.75, d + 2.6), "metal")
    part.box((-w, 3.95, d), (w, 4.12, d + 2.2), "concrete", 2.0)
    for k in range(bays + 1):
        x = -w + 0.1 + k * (width - 0.2) / bays
        part.tube((x, 0, d + 2.1), (x, 7.4, d + 2.1), 0.07, 0.07, "metal", 8)
    for h in (0.5, 0.8, 1.1):
        part.tube((-w, 4.12 + h, d + 2.12), (w, 4.12 + h, d + 2.12), 0.025, 0.025, "metal", 5)
    part.quad((-w + 11, 7.75, d + 2.4), (w - 11, 7.75, d + 2.4), (w - 11, 9.9, d + 2.4), (-w + 11, 9.9, d + 2.4), "boards", 1.0,
              [(0, 5 / 6), (1, 5 / 6), (1, 1), (0, 1)])
    part.quad((w - 11, 7.75, d + 2.35), (-w + 11, 7.75, d + 2.35), (-w + 11, 9.9, d + 2.35), (w - 11, 9.9, d + 2.35), "metal", 1.0)
    # The tower of the race control.
    part.box((-4.5, 7.75, -3.5), (4.5, 8.4, 2.5), "plaster", 3.0)
    wall(part, (-4.5, 8.4, 2.5), (1, 0, 0), 9, 2.2, [(0.2, 0.1, 8.6, 1.9, "window")], "plaster", 3.0)
    wall(part, (4.5, 8.4, 2.5), (0, 0, -1), 6, 2.2, [(0.2, 0.1, 5.6, 1.9, "window")], "plaster", 3.0)
    wall(part, (-4.5, 8.4, -3.5), (0, 0, 1), 6, 2.2, [(0.2, 0.1, 5.6, 1.9, "window")], "plaster", 3.0)
    wall(part, (4.5, 8.4, -3.5), (-1, 0, 0), 9, 2.2, [], "plaster", 3.0)
    part.box((-5, 10.6, -4), (5, 10.85, 3.2), "metal")
    part.make(name)


STAND = {"rows": 12, "rise": 0.42, "deep": 0.82, "first": 1.3, "long": 30.0}


def stand(name):
    """home_scenery.gd knows STAND too, to put people on the seats."""
    part = Part()
    rows, rise, deep, first, long = (STAND[k] for k in ("rows", "rise", "deep", "first", "long"))
    w = long / 2
    for r in range(rows):
        z, y = -r * deep, first + r * rise
        part.box((-w, y - 0.14, z - deep), (w, y, z), "concrete", 2.0)
        part.quad((-w, y - rise, z - 0.0), (w, y - rise, z), (w, y, z), (-w, y, z), "concrete", 2.0)
        for block in range(3):
            x0 = -w + 0.6 + block * 9.8
            for s in range(16):
                x = x0 + s * 0.56
                mat = "seat_red" if (r * 2 + s + block * 5) % 11 > 2 else "seat_white"
                part.box((x, y + 0.36, z - 0.72), (x + 0.46, y + 0.41, z - 0.32), mat)
                part.box((x, y + 0.41, z - 0.75), (x + 0.46, y + 0.75, z - 0.71), mat)
    top, back = first + (rows - 1) * rise, -rows * deep
    part.box((-w, 0, 0.0), (w, first + 0.95, 0.12), "concrete", 2.0)
    part.quad((w, 0, back), (-w, 0, back), (-w, top + 1.4, back), (w, top + 1.4, back), "corrugated", 1.0)
    part.quad((-w, top, back + 0.05), (w, top, back + 0.05), (w, top + 1.4, back + 0.05), (-w, top + 1.4, back + 0.05), "corrugated", 1.0)
    for s in (1, -1):
        p = [(s * w, 0, 0), (s * w, 0, back), (s * w, top + 1.4, back), (s * w, top, back + deep), (s * w, first, 0)]
        if s < 0:
            p.reverse()
        part.face(p, [(q[2], q[1]) for q in p], "corrugated")
    # The roof hangs from the frames behind.
    high = top + 4.4
    for k in range(6):
        x = -w + 0.3 + k * (long - 0.6) / 5
        part.box((x - 0.11, 0, back - 0.55), (x + 0.11, high + 0.3, back - 0.25), "metal")
        part.tube((x, high + 0.2, back - 0.4), (x, high + 1.0, 1.2), 0.1, 0.06, "metal", 6)
        part.tube((x, high - 2.2, back - 0.3), (x, high + 0.45, back + 4.0), 0.06, 0.06, "metal", 6)
    a, b = (back - 0.7, high + 0.25), (1.6, high + 1.05)
    part.quad((-w - 0.5, b[1], b[0]), (w + 0.5, b[1], b[0]), (w + 0.5, a[1], a[0]), (-w - 0.5, a[1], a[0]), "corrugated", 1.0)
    part.quad((w + 0.5, b[1] - 0.12, b[0]), (-w - 0.5, b[1] - 0.12, b[0]), (-w - 0.5, a[1] - 0.12, a[0]), (w + 0.5, a[1] - 0.12, a[0]), "corrugated", 1.0)
    part.quad((-w - 0.5, b[1] - 0.75, b[0] + 0.02), (w + 0.5, b[1] - 0.75, b[0] + 0.02), (w + 0.5, b[1] + 0.1, b[0] + 0.02), (-w - 0.5, b[1] + 0.1, b[0] + 0.02), "seat_red")
    part.make(name)


def gantry():
    part = Part()
    half = 10.4
    for s in (1, -1):
        for dz in (-0.45, 0.45):
            part.tube((s * half, 0, dz), (s * half, 7.6, dz), 0.09, 0.09, "metal", 8)
        for k in range(6):
            y = 0.4 + k * 1.2
            z = 0.45 if k % 2 else -0.45
            part.tube((s * half, y, -z), (s * half, y + 1.2, z), 0.04, 0.04, "metal", 5)
        part.box((s * half - 0.5, 0, -0.8), (s * half + 0.5, 0.35, 0.8), "concrete", 2.0)
    for y in (6.0, 7.6):
        for dz in (-0.45, 0.45):
            part.tube((-half, y, dz), (half, y, dz), 0.08, 0.08, "metal", 8)
    for z, s in ((0.56, 1), (-0.56, -1)):
        a, b, c, d = (-s * 7.5, 6.0, z), (s * 7.5, 6.0, z), (s * 7.5, 7.7, z), (-s * 7.5, 7.7, z)
        part.quad(a, b, c, d, "boards", 1.0, [(0, 5 / 6), (1, 5 / 6), (1, 1), (0, 1)])
        part.quad(b, a, d, c, "metal", 1.0)
    # The start lights.
    for k in range(5):
        x = -1.6 + k * 0.8
        for z in (-0.62, 0.62):
            part.box((x - 0.2, 5.1, z - 0.08), (x + 0.2, 5.95, z + 0.08), "rubber_black")
            for y in (5.32, 5.72):
                s = 1 if z > 0 else -1
                part.tube((x, y, z), (x, y, z + s * 0.11), 0.13, 0.13, "rubber_black", 10)
                n = 10
                ring = [(x + math.cos(i * math.tau / n) * 0.12 * s, y + math.sin(i * math.tau / n) * 0.12, z + s * 0.09) for i in range(n)]
                part.face(ring, [(0, 0)] * n, "lamp_red")
    part.make("Gantry")


def board(index):
    part = Part()
    v = 1 - (index + 1) / 6
    part.quad((-3, 0.35, 0.05), (3, 0.35, 0.05), (3, 1.1, 0.05), (-3, 1.1, 0.05), "boards", 1.0, [(0, v), (1, v), (1, v + 1 / 6), (0, v + 1 / 6)])
    part.quad((3, 0.35, -0.02), (-3, 0.35, -0.02), (-3, 1.1, -0.02), (3, 1.1, -0.02), "metal")
    for x in (-2.7, -0.9, 0.9, 2.7):
        part.box((x - 0.04, 0, -0.1), (x + 0.04, 1.12, 0.02), "metal")
        part.tube((x, 1.0, -0.06), (x, 0, -0.65), 0.025, 0.025, "metal", 4)
    part.make("Board_%d" % index)


# ---------------------------------------------------------------- pictures of far trees

def photograph(obj, name, height, wide):
    """A picture of the tree without light. Far away, it stands in for the model."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.cycles.transparent_max_bounces = 40
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = int(512 * wide / height)
    scene.render.resolution_y = 512
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.filepath = os.path.join(OUT, "textures", name + ".png")
    for slot in obj.data.materials:
        slot.use_nodes = True
        nodes, links = slot.node_tree.nodes, slot.node_tree.links
        nodes.clear()
        if slot.name == "hedge_inside":
            plain, out = nodes.new("ShaderNodeEmission"), nodes.new("ShaderNodeOutputMaterial")
            plain.inputs["Color"].default_value = (0.012, 0.022, 0.007, 1)
            links.new(plain.outputs[0], out.inputs["Surface"])
            continue
        file = {"bark": "bark.jpg"}.get(slot.name, slot.name + ".png")
        picture = nodes.new("ShaderNodeTexImage")
        picture.image = bpy.data.images.load(os.path.join(OUT, "textures", file), check_existing=True)
        hidden = nodes.new("ShaderNodeAmbientOcclusion")
        hidden.inputs["Distance"].default_value = 1.6
        dark = nodes.new("ShaderNodeMix")
        dark.data_type, dark.blend_type = "RGBA", "MULTIPLY"
        dark.inputs[0].default_value = 0.75
        links.new(picture.outputs["Color"], dark.inputs[6])
        links.new(hidden.outputs["Color"], dark.inputs[7])
        glow, clear, mix, out = (nodes.new(n) for n in ("ShaderNodeEmission", "ShaderNodeBsdfTransparent", "ShaderNodeMixShader", "ShaderNodeOutputMaterial"))
        links.new(dark.outputs[2], glow.inputs["Color"])
        links.new(picture.outputs["Alpha"], mix.inputs[0])
        links.new(clear.outputs[0], mix.inputs[1])
        links.new(glow.outputs[0], mix.inputs[2])
        links.new(mix.outputs[0], out.inputs["Surface"])
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(camera)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = max(height, wide)
    camera.location = (0, -60, height / 2)
    camera.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = camera
    for other in scene.objects:
        other.hide_render = other is not obj
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(camera)


def flat_tree(name, picture, height, wide):
    part = Part()
    for k in range(2):
        d = Vector((math.cos(k * math.pi / 2), 0, math.sin(k * math.pi / 2))) * wide / 2
        up = Vector((0, height, 0))
        points = (-d, d, d + up, -d + up)
        normals = [(p - Vector((0, height * 0.35, 0))).normalized() + Vector((0, 0.5, 0)) for p in points]
        part.face(points, [(0, 0), (1, 0), (1, 1), (0, 1)], picture, normals)
    part.make(name)


def export(name):
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_yup=True, export_apply=True,
                              export_materials="PLACEHOLDER" if False else "EXPORT", export_image_format="NONE")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    trees = [
        ("Linden", lambda lod: broadleaf("Linden", 11, 11.0, 8.6, 2.3, "leaves_linden", (640, 170)[lod], (1.45, 2.6)[lod], lod), 11.8, 10.4),
        ("Birch", lambda lod: broadleaf("Birch", 23, 10.5, 5.2, 2.0, "leaves_birch", (520, 140)[lod], (1.2, 2.2)[lod], lod), 11.2, 7.0),
        ("Spruce", lambda lod: spruce("Spruce", 5, 14.0, lod), 14.6, 7.2),
    ]
    for name, make, height, wide in trees:
        obj = make(0)
        make(1)
        photograph(obj, name.lower() + "_far", height, wide)
        flat_tree(name + "_2", name.lower() + "_far", height, wide)
    hedge()
    for mat in bpy.data.materials:
        mat.use_nodes = False
    export("trees.glb")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    house("House_0", 10.5, 9.0, 2, "plaster", 3.0, 3.9, 2.5)
    house("House_1", 8.4, 9.6, 2, "bricks", 2.0, 4.4, 2.6)
    house("House_2", 13.0, 8.4, 1, "plaster", 3.0, 3.6, 2.5)
    flats("Flats", 27.0, 12.0, 4)
    pits("Pits")
    stand("Stand")
    gantry()
    for k in range(6):
        board(k)
    export("buildings.glb")


main()
