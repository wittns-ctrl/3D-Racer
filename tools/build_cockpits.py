"""Builds the insides of the Challenger (its model has none) and the Corvette (its model
has only bare shapes). Run it from the project folder with:

    blender -b --python tools/build_cockpits.py

It writes assets/cars/cockpits/*.glb. Places are like in the game: X = left, Y = up,
Z = forwards, in metres from the middle of the car at ground level.
"""
import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/cars/cockpits")
# Name: colour, roughness, metallic
MATERIALS = {
    "cockpit_leather": ((0.028, 0.028, 0.031), 0.62, 0.0),
    "cockpit_soft": ((0.05, 0.05, 0.054), 0.8, 0.0),
    "cockpit_plastic": ((0.018, 0.018, 0.02), 0.45, 0.0),
    "cockpit_gloss": ((0.006, 0.006, 0.007), 0.12, 0.0),
    "cockpit_metal": ((0.42, 0.43, 0.45), 0.32, 1.0),
    "cockpit_dark_metal": ((0.1, 0.1, 0.11), 0.35, 1.0),
    "cockpit_cloth": ((0.075, 0.075, 0.08), 0.95, 0.0),
    "cockpit_carpet": ((0.012, 0.012, 0.013), 1.0, 0.0),
    "cockpit_stitch": ((0.45, 0.03, 0.03), 0.7, 0.0),
    "cockpit_mirror": ((0.55, 0.57, 0.6), 0.05, 1.0),
    "cockpit_mark": ((0.75, 0.76, 0.78), 0.5, 0.0),
    "cockpit_red": ((0.6, 0.02, 0.02), 0.35, 0.0),
}
parts = []


def material(name):
    found = bpy.data.materials.get(name)
    if found:
        return found
    color, rough, metal = MATERIALS[name]
    new = bpy.data.materials.new(name)
    new.use_nodes = True
    shader = next(n for n in new.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    return new


def finish(obj, mat, angle=40):
    """Applies the modifiers and smooths everything but the sharp edges."""
    if mat:
        obj.data.materials.clear()
        obj.data.materials.append(material(mat))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    obj = bpy.context.view_layer.objects.active
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    parts.append(obj)
    return obj


def from_mesh(bm, name="part"):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def turn(rot):
    return Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X") \
        @ Matrix.Rotation(math.radians(rot[2]), 4, "Z")


def box(c, size, r, mat, rot=(0, 0, 0), segments=3, squeeze=None):
    """A box with round edges. squeeze makes its top (+Y) smaller, as (x, z)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        if squeeze and v.co.y > 0:
            v.co.x *= squeeze[0]
            v.co.z *= squeeze[1]
    r = min(r, min(size) * 0.49)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=r, segments=segments, profile=0.5, affect="EDGES")
    bm.transform(Matrix.Translation(c) @ turn(rot))
    return finish(from_mesh(bm), mat, 50)


def tube(points, radius, mat, closed=False, res=6, flat=1.0, smooth=True):
    """A round bar along some points."""
    curve = bpy.data.curves.new("tube", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = res // 2
    curve.use_fill_caps = True
    curve.resolution_u = 5
    line = curve.splines.new("BEZIER" if smooth else "POLY")
    if smooth:
        line.bezier_points.add(len(points) - 1)
        for p, co in zip(line.bezier_points, points):
            p.co = co
            p.handle_left_type = p.handle_right_type = "AUTO"
    else:
        line.points.add(len(points) - 1)
        for p, co in zip(line.points, points):
            p.co = (*co, 1)
    line.use_cyclic_u = closed
    obj = bpy.data.objects.new("tube", curve)
    bpy.context.collection.objects.link(obj)
    return finish(obj, mat, 60)


def round_rect(w, h, r, n=5):
    points = []
    for cx, cy, a in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90),
                      (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(n + 1):
            t = math.radians(a + 90 * i / n)
            points.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    return points


def plate(c, outline, depth, mat, rot=(0, 0, 0), bevel=0.002, hole=None):
    """A flat shape cut from a plate. outline is in X and Y, seen from the driver's side."""
    place = Matrix.Translation(c) @ turn(rot)
    bm = bmesh.new()
    n = len(outline)
    front = [bm.verts.new((x, y, -depth / 2)) for x, y in outline]
    back = [bm.verts.new((x, y, depth / 2)) for x, y in outline]
    for i in range(n):
        bm.faces.new((front[i], front[(i + 1) % n], back[(i + 1) % n], back[i]))
    if hole:
        f2 = [bm.verts.new((x, y, -depth / 2)) for x, y in hole]
        b2 = [bm.verts.new((x, y, depth / 2)) for x, y in hole]
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((f2[j], f2[i], b2[i], b2[j]))
            bm.faces.new((front[j], front[i], f2[i], f2[j]))
            bm.faces.new((back[i], back[j], b2[j], b2[i]))
    else:
        bm.faces.new(front[::-1])
        bm.faces.new(back)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel:
        sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 1.0]
        bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=2, profile=0.5, affect="EDGES")
    bm.transform(place)
    return finish(from_mesh(bm), mat, 35)


def disc(c, radius, depth, mat, rot=(0, 0, 0), bevel=0.002, n=28):
    ring = [(radius * math.cos(math.tau * i / n), radius * math.sin(math.tau * i / n)) for i in range(n)]
    return plate(c, ring, depth, mat, rot, bevel)


def ring(c, outer, inner, depth, mat, rot=(0, 0, 0), bevel=0.0015, n=32):
    def circle(r):
        return [(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n)) for i in range(n)]
    return plate(c, circle(outer), depth, mat, rot, bevel, circle(inner))


def loft(rows, mats, flip=False):
    """A smooth sheet through rows of points. Each row has its own material."""
    bm = bmesh.new()
    grid = [[bm.verts.new(p) for p in row] for row in rows]
    names = []
    for i in range(len(rows) - 1):
        mat = mats if isinstance(mats, str) else mats[i]
        if mat not in names:
            names.append(mat)
        for j in range(len(rows[0]) - 1):
            quad = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
            bm.faces.new(quad[::-1] if flip else quad).material_index = names.index(mat)
    obj = from_mesh(bm)
    for name in names:
        obj.data.materials.append(material(name))
    return finish(obj, None, 42)


def spread(profile, steps=5):
    """Rounds a list of (z, y) corners with a smooth curve through them."""
    points = []
    for i in range(len(profile) - 1):
        p0 = profile[max(i - 1, 0)]
        p1, p2 = profile[i], profile[i + 1]
        p3 = profile[min(i + 2, len(profile) - 1)]
        for k in range(steps):
            t = k / steps
            points.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                                       + (3 * b - a - 3 * c + d) * t ** 3)
                                for a, b, c, d in zip(p0, p1, p2, p3)))
    points.append(profile[-1])
    return points


def stitches(points, mat="cockpit_stitch", length=0.0065, gap=0.0045, size=0.0011):
    """A row of thread along a line."""
    line = [Vector(p) for p in points]
    bm = bmesh.new()
    left = 0.0
    for a, b in zip(line, line[1:]):
        way = b - a
        far = way.length
        if far < 1e-6:
            continue
        way.normalize()
        at = left
        while at + length < far:
            made = bmesh.ops.create_cube(bm, size=1)["verts"]
            place = Matrix.Translation(a + way * (at + length / 2)) @ way.to_track_quat("X", "Y").to_matrix().to_4x4()
            for v in made:
                v.co = place @ Vector((v.co.x * length, v.co.y * size, v.co.z * size))
            at += length + gap
        left = max(at - far, 0.0)
    return finish(from_mesh(bm), mat)


def vent(c, w, h, rot=(0, 0, 0), slats=4, frame="cockpit_metal"):
    m = Matrix.Translation(c) @ turn(rot)

    def at(x, y, z):
        return m @ Vector((x, y, z))
    r = min(w, h) * 0.22
    plate(at(0, 0, 0.012), round_rect(w, h, r), 0.004, "cockpit_gloss", rot, 0)
    plate(at(0, 0, 0), round_rect(w + 0.012, h + 0.012, r + 0.005), 0.02, frame, rot, 0.002, round_rect(w, h, r))
    for i in range(slats):
        y = h * ((i + 1) / (slats + 1) - 0.5)
        box(at(0, y, 0.002), (w * 0.97, 0.003, 0.016), 0.001, "cockpit_plastic", (rot[0] + 18, rot[1], rot[2]), 1)
    box(at(0, 0, -0.004), (0.012, h * 0.3, 0.012), 0.003, frame, rot, 2)


def knob(c, r, rot, mat="cockpit_metal"):
    m = Matrix.Translation(c) @ turn(rot)
    ring(m @ Vector((0, 0, -0.004)), r * 1.18, r * 0.9, 0.006, "cockpit_gloss", rot)
    disc(m @ Vector((0, 0, -0.012)), r, 0.022, mat, rot, 0.003)
    box(m @ Vector((0, r * 0.62, -0.0235)), (0.002, r * 0.5, 0.0012), 0.0004, "cockpit_mark", rot, 1)


def buttons(c, count, gap, size, rot, mat="cockpit_plastic"):
    m = Matrix.Translation(c) @ turn(rot)
    for i in range(count):
        x = (i - (count - 1) / 2) * gap
        box(m @ Vector((x, 0, 0)), (size[0], size[1], 0.01), 0.002, mat, rot, 2)
        box(m @ Vector((x, 0, -0.0052)), (size[0] * 0.4, 0.0018, 0.0008), 0.0003, "cockpit_mark", rot, 1)


def seat(x, z, y, width=0.5, lean=-16):
    """A sports seat. y is the height of the cushion."""
    box((x, y - 0.02, z), (width * 0.64, 0.12, 0.5), 0.045, "cockpit_cloth", (-5, 0, 0), 4)
    for side in (-1, 1):
        box((x + side * width * 0.4, y + 0.02, z), (0.1, 0.15, 0.5), 0.045, "cockpit_leather", (-5, 0, side * 14), 4)
    back = Matrix.Translation((x, y + 0.02, z - 0.24)) @ turn((lean, 0, 0))
    box(back @ Vector((0, 0.3, 0)), (width * 0.6, 0.6, 0.11), 0.045, "cockpit_cloth", (lean, 0, 0), 4)
    for side in (-1, 1):
        box(back @ Vector((side * width * 0.39, 0.27, 0.03)), (0.1, 0.52, 0.15), 0.045, "cockpit_leather",
            (lean, side * -14, 0), 4)
        stitches([back @ Vector((side * width * 0.29, k / 10 * 0.5 + 0.05, 0.063)) for k in range(11)])
        tube([back @ Vector((side * 0.05, 0.58, 0)), back @ Vector((side * 0.05, 0.7, 0))], 0.006, "cockpit_metal")
    box(back @ Vector((0, 0.73, 0.01)), (0.27, 0.18, 0.1), 0.04, "cockpit_leather", (lean, 0, 0), 4)


def steering_wheel(radius, flat_bottom, spokes, accent):
    """Lies in X and Y, and Z points at the driver. Returns its parts."""
    global parts
    keep, parts = parts, []
    rim = []
    for i in range(40):
        t = math.tau * i / 40
        x, y = radius * math.cos(t), radius * math.sin(t)
        rim.append((x, max(y, -radius * flat_bottom), 0))
    tube(rim, 0.0155, "cockpit_leather", True, 10)
    # Thumb rests and a coloured band at the top.
    for side in (-1, 1):
        t = math.radians(90 - side * 52)
        tube([(radius * 0.985 * math.cos(t + k * 0.09), radius * 0.985 * math.sin(t + k * 0.09), 0.004)
              for k in range(-2, 3)], 0.0175, "cockpit_leather", False, 10)
    tube([(radius * math.cos(math.radians(90 + k)), radius * math.sin(math.radians(90 + k)), 0)
          for k in (-3, 0, 3)], 0.0163, accent, False, 10)
    stitches([((radius - 0.0135) * math.cos(math.tau * i / 60), max((radius - 0.0135) * math.sin(math.tau * i / 60),
              -radius * flat_bottom + 0.0135), 0.0085) for i in range(61)], length=0.004, gap=0.004)
    # The pad in the middle, with a ring.
    box((0, -0.002, 0.004), (0.125, 0.096, 0.05), 0.024, "cockpit_leather", (0, 0, 0), 4)
    ring((0, 0.002, 0.03), 0.027, 0.0235, 0.004, "cockpit_metal", (0, 180, 0), 0.001)
    disc((0, 0.002, 0.029), 0.0235, 0.003, "cockpit_gloss", (0, 180, 0), 0.0005)
    for angle in spokes:
        t = math.radians(angle)
        out = Vector((math.cos(t), math.sin(t), 0))
        across = Vector((-out.y, out.x, 0))
        for side in ((-1, 1) if angle == 270 else (0,)):
            wide = 0.02 if angle == 270 else 0.042
            near, far = 0.05, radius * (flat_bottom if angle == 270 else 0.97)
            middle = out * ((near + far) / 2) + across * side * 0.022
            box(middle + Vector((0, 0, -0.004)), (far - near + 0.01, wide, 0.014), 0.005,
                "cockpit_dark_metal" if angle == 270 else "cockpit_plastic", (0, 0, angle), 3)
        if angle != 270:
            # Buttons, and a thin bright edge.
            box(out * 0.098 + Vector((0, 0, 0.004)), (0.052, 0.034, 0.01), 0.004, "cockpit_gloss", (0, 0, angle), 3)
            for bx, by in ((-0.012, 0.008), (0.012, 0.008), (-0.012, -0.008), (0.012, -0.008)):
                box(out * (0.098 + bx) + across * by + Vector((0, 0, 0.0095)), (0.017, 0.011, 0.004), 0.0015,
                    "cockpit_plastic", (0, 0, angle), 2)
                box(out * (0.098 + bx) + across * by + Vector((0, 0, 0.0117)), (0.006, 0.0014, 0.0006), 0.0002,
                    "cockpit_mark", (0, 0, 0), 1)
            box(out * 0.1 - across * 0.023 * (1 if out.x > 0 else -1) + Vector((0, 0, 0.003)), (0.085, 0.004, 0.008),
                0.0015, "cockpit_metal", (0, 0, angle), 2)
    # Shift paddles behind the rim.
    for side in (-1, 1):
        box((side * radius * 0.68, 0.045, -0.032), (0.022, 0.08, 0.005), 0.002, "cockpit_dark_metal", (0, side * 8, -side * 12), 2)
    made, parts = parts, keep
    return made


def door(side, x, z0, z1, top, y0, lean):
    """The inside of a door, with a handle, an armrest and a speaker."""
    s = side
    profile = [(x + lean, top + 0.005), (x + 0.012, top), (x, top - 0.02), (x + 0.012, top - 0.11), (x + 0.02, top - 0.17),
               (x - 0.045, top - 0.205), (x - 0.055, top - 0.235), (x + 0.005, top - 0.28), (x + 0.02, y0 + 0.16),
               (x - 0.015, y0 + 0.1), (x - 0.02, y0)]
    line = spread(profile, 4)
    zs = [z0 + (z1 - z0) * k / 14 for k in range(15)]
    rows = [[(s * px, py - 0.02 * max(0, (z - z0) / (z1 - z0) - 0.6), z) for z in zs] for px, py in line]
    n = len(line) - 1
    mats = ["cockpit_soft" if i < 9 else "cockpit_cloth" if i < 17 else "cockpit_leather" if i < 28 else "cockpit_plastic"
            for i in range(n)]
    loft(rows, mats, flip=side > 0)
    mid = (z0 + z1) / 2
    stitches([(s * (x - 0.0015), top - 0.022, z) for z in zs])
    stitches([(s * (x - 0.052), top - 0.198, z) for z in zs[2:-2]])
    # The strip, the handle and the switches.
    box((s * (x + 0.006), top - 0.095, mid + 0.1), (0.012, 0.03, (z1 - z0) * 0.62), 0.004, "cockpit_dark_metal", (3, 0, 0), 3)
    box((s * (x - 0.004), top - 0.075, z1 - 0.28), (0.02, 0.05, 0.13), 0.009, "cockpit_gloss", (0, 0, 0), 3)
    box((s * (x - 0.014), top - 0.075, z1 - 0.28), (0.01, 0.022, 0.1), 0.004, "cockpit_metal", (0, s * 5, 0), 3)
    tube([(s * (x - 0.02), top - 0.19, mid + 0.18), (s * (x - 0.05), top - 0.12, mid + 0.15),
          (s * (x - 0.05), top - 0.115, mid - 0.02), (s * (x - 0.02), top - 0.19, mid - 0.06)], 0.013, "cockpit_leather", False, 8)
    for k in range(3):
        box((s * (x - 0.03), top - 0.194, mid + 0.29 - k * 0.032), (0.028, 0.008, 0.024), 0.003, "cockpit_gloss", (0, 0, 0), 2)
    ring((s * (x + 0.004), y0 + 0.14, z1 - 0.2), 0.082, 0.072, 0.014, "cockpit_metal", (0, 90, 0))
    disc((s * (x + 0.006), y0 + 0.14, z1 - 0.2), 0.072, 0.01, "cockpit_soft", (0, 90, 0))


def dash(profile, half, bow, mats, curve=0.0):
    """The dashboard, from door to door. bow brings its ends closer to the driver."""
    line = spread(profile, 5)
    xs = [half * (k / 20 - 1) for k in range(41)]
    rows = [[(x, y - curve * (x / half) ** 4, z - bow * (x / half) ** 2) for x in xs] for z, y in line]
    count = len(line) - 1
    per = [mats[min(i // 5, len(mats) - 1)] for i in range(count)]
    loft(rows, per)
    return xs


def mirror(c, w, h, stem_top):
    box(c, (w, h, 0.032), 0.014, "cockpit_plastic", (6, 8, 0), 4)
    m = Matrix.Translation(c) @ turn((6, 8, 0))
    plate(m @ Vector((0, 0, -0.0165)), round_rect(w - 0.012, h - 0.012, 0.014), 0.002, "cockpit_mirror", (6, 8, 0), 0)
    tube([m @ Vector((0, 0.005, 0.012)), Vector(c) + Vector((0, 0.03, 0.05)), Vector(stem_top)], 0.008, "cockpit_plastic")


def cluster(c, w, h, tilt, hood_reach, trim):
    """The instruments: a frame, a hood above it, and a dark back. The game adds the screen."""
    rot = (-tilt, 0, 0)
    m = Matrix.Translation(c) @ turn(rot)
    plate(m @ Vector((0, 0, 0.012)), round_rect(w + 0.02, h + 0.02, 0.03), 0.01, "cockpit_gloss", rot, 0)
    plate(m @ Vector((0, 0, -0.004)), round_rect(w + 0.03, h + 0.03, 0.034), 0.022, trim, rot, 0.003,
          round_rect(w, h, 0.026))
    rows = []
    for depth, grow in ((-hood_reach, 0.03), (-hood_reach + 0.012, 0.046), (0.0, 0.055), (0.1, 0.05), (0.2, 0.01)):
        row = []
        for k in range(25):
            t = math.pi * k / 24
            px = (w / 2 + grow) * max(-1, min(1, 1.12 * math.cos(t)))
            py = -h / 2 + (h + grow) * min(1, 1.25 * math.sin(t)) ** 0.8
            sink = (1 - math.sin(t)) * max(0, -depth) * 0.75
            row.append(m @ Vector((px, py, depth + sink)))
        rows.append(row)
    loft(rows, "cockpit_leather")
    inner = [[m @ Vector((p[0], p[1], p[2])) for p in
              [((m.inverted() @ v).x * 0.965, (m.inverted() @ v).y - 0.006, (m.inverted() @ v).z) for v in row]]
             for row in rows[:3]]
    loft(inner, "cockpit_soft", flip=True)
    loft([rows[0], inner[0]], "cockpit_leather", flip=True)
    stitches([Vector(p) + Vector((0, 0.001, 0)) for p in rows[1][3:-3]])


def column(c, tilt, length):
    m = Matrix.Translation(c) @ turn((-tilt, 0, 0))
    box(m @ Vector((0, -0.034, 0.03 + length / 2)), (0.1, 0.066, length), 0.025, "cockpit_plastic", (-tilt, 0, 0), 4)
    for side in (-1, 1):
        start = m @ Vector((side * 0.045, 0.008, 0.06))
        end = m @ Vector((side * 0.165, 0.025, 0.045))
        tube([start, end], 0.007, "cockpit_plastic")
        tube([m @ Vector((side * 0.135, 0.021, 0.049)), end], 0.0095, "cockpit_gloss")


def shell(source, keep, inset):
    """The roof lining and pillars: the car's own body, moved inwards and turned inside out."""
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, source))
    body = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Body"))
    names = [m.name for m in body.data.materials]
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.transform(Matrix.Rotation(math.radians(-90), 4, "X") @ body.matrix_world)
    drop = [f for f in bm.faces if not (names[f.material_index].split(".")[0] in ("paint", "Chrom", "Black")
            and all(keep(v.co) for v in f.verts))]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0015)
    bm.normal_update()
    middle = Vector((0, 0.9, -0.3))
    for v in bm.verts:
        inward = v.normal if v.normal.dot(middle - v.co) > 0 else -v.normal
        v.co += inward * inset
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.normal_update()
    for layer in list(bm.loops.layers.uv):
        bm.loops.layers.uv.remove(layer)
    for f in bm.faces:
        f.material_index = 0
    for o in [o for o in bpy.data.objects if o not in parts]:
        bpy.data.objects.remove(o)
    finish(from_mesh(bm), "cockpit_cloth", 60)


def save(name, wheel_parts, wheel_place, wheel_tilt):
    def join(objects, title):
        bpy.ops.object.select_all(action="DESELECT")
        for o in objects:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        bpy.ops.object.join()
        joined = bpy.context.view_layer.objects.active
        joined.name = title
        joined.data.name = title
        return joined
    to_blender = Matrix.Rotation(math.radians(90), 4, "X")
    back = to_blender.inverted()
    interior = join(parts, "Interior")
    interior.data.transform(to_blender)
    wheel = join(wheel_parts, "SteeringWheel")
    wheel.data.transform(to_blender)
    pivot = Matrix.Translation(wheel_place) @ Matrix.Rotation(math.radians(wheel_tilt), 4, "X") \
        @ Matrix.Rotation(math.pi, 4, "Y")
    wheel.matrix_world = to_blender @ pivot @ back
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              export_apply=True, export_texcoords=False)
    print("Built", name, len(interior.data.polygons), "+", len(wheel.data.polygons), "faces")


def start():
    global parts
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = []


def challenger():
    start()
    shell("assets/cars/challenger/challenger.gltf",
          lambda p: p.y > 0.93 and abs(p.x) < 0.93 and -1.95 < p.z < 1.06 and not (p.z > 0.86 and p.y < 0.98), 0.022)
    # From the windscreen, over the top, down the face to the floor: (z, y).
    face = [(1.04, 0.9), (0.86, 0.925), (0.66, 0.932), (0.53, 0.918), (0.485, 0.885), (0.488, 0.835), (0.478, 0.8),
            (0.49, 0.72), (0.56, 0.65), (0.62, 0.5), (0.8, 0.26)]
    xs = dash(face, 0.815, 0.05, ["cockpit_soft", "cockpit_soft", "cockpit_leather", "cockpit_leather", "cockpit_leather",
                                  "cockpit_dark_metal", "cockpit_leather", "cockpit_leather", "cockpit_plastic",
                                  "cockpit_carpet"], 0.02)
    stitches([(x, 0.9215 - 0.02 * (x / 0.815) ** 4, 0.527 - 0.05 * (x / 0.815) ** 2) for x in xs if abs(x) < 0.79])
    stitches([(x, 0.79 - 0.02 * (x / 0.815) ** 4, 0.4725 - 0.05 * (x / 0.815) ** 2) for x in xs if x < -0.2 and x > -0.78])
    cluster((0.37, 0.898, 0.45), 0.31, 0.118, 14, 0.075, "cockpit_metal")
    column((0.37, 0.772, 0.27), 16, 0.17)
    # The middle: a wide frame turned a little to the driver, as in the real car.
    rot = (-10, 6, 0)
    m = Matrix.Translation((0.015, 0.79, 0.45)) @ turn(rot)
    plate(m @ Vector((0, -0.01, 0.012)), round_rect(0.29, 0.29, 0.03), 0.05, "cockpit_plastic", rot, 0.008)
    plate(m @ Vector((0, 0.022, -0.014)), round_rect(0.216, 0.138, 0.012), 0.008, "cockpit_gloss", rot, 0.002)
    plate(m @ Vector((0, -0.01, -0.013)), round_rect(0.296, 0.296, 0.033), 0.008, "cockpit_metal", rot, 0.002,
          round_rect(0.28, 0.28, 0.026))
    for side in (-1, 1):
        vent(m @ Vector((side * 0.122, 0.022, -0.012)), 0.024, 0.13, rot, 9, "cockpit_dark_metal")
        knob(m @ Vector((side * 0.105, -0.092, -0.014)), 0.019, rot)
    knob(m @ Vector((0, -0.092, -0.014)), 0.015, rot)
    buttons(m @ Vector((0, -0.127, -0.016)), 8, 0.03, (0.026, 0.014), rot)
    for side in (-1, 1):
        buttons(m @ Vector((side * 0.052, -0.092, -0.016)), 2, 0.026, (0.022, 0.018), rot)
    for side in (-1, 1):
        vent((side * 0.715, 0.848, 0.442), 0.105, 0.062, (-8, side * -7, 0), 4)
    # The glove box, and a light switch.
    plate((-0.46, 0.685, 0.489), round_rect(0.46, 0.15, 0.02), 0.012, "cockpit_soft", (-26, -3, 0), 0.004)
    box((-0.46, 0.735, 0.462), (0.09, 0.014, 0.012), 0.005, "cockpit_metal", (-26, -3, 0), 3)
    knob((0.6, 0.745, 0.44), 0.02, (-12, 5, 0), "cockpit_plastic")
    # The console between the seats, with the shifter.
    box((0, 0.42, -0.06), (0.27, 0.36, 1.1), 0.03, "cockpit_plastic", (0, 0, 0), 4)
    box((0, 0.6, 0.16), (0.225, 0.014, 0.56), 0.006, "cockpit_dark_metal", (-3, 0, 0), 3)
    box((0, 0.63, -0.38), (0.23, 0.08, 0.38), 0.032, "cockpit_leather", (0, 0, 0), 4)
    for side in (-1, 1):
        stitches([(side * 0.082, 0.671, z / 100) for z in range(-54, -21, 2)])
    for z in (-0.04, -0.13):
        ring((0.0, 0.612, z), 0.042, 0.036, 0.012, "cockpit_metal", (90, 0, 0))
        disc((0.0, 0.607, z), 0.036, 0.008, "cockpit_carpet", (90, 0, 0))
    box((0.0, 0.612, 0.17), (0.075, 0.01, 0.16), 0.004, "cockpit_gloss", (-3, 0, 0), 3)
    tube([(0, 0.6, 0.18), (0, 0.69, 0.165)], 0.011, "cockpit_metal")
    box((0, 0.712, 0.158), (0.062, 0.05, 0.078), 0.021, "cockpit_leather", (-8, 0, 0), 4)
    box((0, 0.738, 0.158), (0.03, 0.004, 0.045), 0.002, "cockpit_metal", (-8, 0, 0), 2)
    buttons((0, 0.614, 0.32), 5, 0.036, (0.03, 0.016), (80, 0, 0))
    for side in (-1, 1):
        door(side, 0.825, -0.95, 0.82, 0.93, 0.27, 0.05)
        seat(side * 0.39, -0.36, 0.52, 0.52)
        # Sun visor, and the seat belt on the pillar.
        box((side * 0.36, 1.326, 0.17), (0.36, 0.014, 0.12), 0.006, "cockpit_cloth", (17, 0, side * -4), 3)
        tube([(side * 0.72, 1.18, -0.62), (side * 0.73, 0.9, -0.62), (side * 0.76, 0.4, -0.6)], 0.012, "cockpit_plastic")
    box((0, 0.24, 0.0), (1.66, 0.02, 1.7), 0.005, "cockpit_carpet")
    for x, w, h in ((0.48, 0.085, 0.075), (0.33, 0.05, 0.13)):
        box((x, 0.42, 0.66), (w, h, 0.012), 0.004, "cockpit_metal", (-35, 0, 0), 2)
    # The bench at the back.
    box((0, 0.52, -1.0), (1.2, 0.16, 0.42), 0.05, "cockpit_cloth", (-6, 0, 0), 4)
    box((0, 0.8, -1.26), (1.2, 0.5, 0.14), 0.05, "cockpit_cloth", (-18, 0, 0), 4)
    box((0, 1.03, -1.56), (1.3, 0.02, 0.5), 0.008, "cockpit_carpet", (3, 0, 0), 2)
    mirror((0.0, 1.215, 0.36), 0.25, 0.062, (0.0, 1.285, 0.4))
    save("challenger", steering_wheel(0.184, 0.86, (0, 180, 270), "cockpit_leather"), (0.37, 0.815, 0.27), 22)


def corvette():
    start()
    # A little in front of the plain dashboard of the model, so it covers it.
    face = [(0.66, 0.885), (0.52, 0.905), (0.42, 0.9), (0.37, 0.88), (0.352, 0.845), (0.362, 0.8), (0.352, 0.765),
            (0.37, 0.72), (0.43, 0.66), (0.5, 0.56), (0.62, 0.36)]
    xs = dash(face, 0.69, 0.055, ["cockpit_leather", "cockpit_leather", "cockpit_leather", "cockpit_leather",
                                  "cockpit_leather", "cockpit_dark_metal", "cockpit_leather", "cockpit_leather",
                                  "cockpit_plastic", "cockpit_carpet"], 0.018)
    stitches([(x, 0.8835 - 0.018 * (x / 0.69) ** 4, 0.3685 - 0.055 * (x / 0.69) ** 2) for x in xs if abs(x) < 0.67])
    stitches([(x, 0.757 - 0.018 * (x / 0.69) ** 4, 0.3475 - 0.055 * (x / 0.69) ** 2) for x in xs if x < -0.13 and x > -0.66])
    cluster((0.427, 0.872, 0.322), 0.27, 0.106, 14, 0.06, "cockpit_dark_metal")
    column((0.427, 0.802, 0.222), 16.4, 0.13)
    # The screen in the middle looks at the driver.
    rot = (-14, 14, 0)
    m = Matrix.Translation((0.1, 0.81, 0.315)) @ turn(rot)
    plate(m @ Vector((0, 0, 0.02)), round_rect(0.225, 0.165, 0.022), 0.06, "cockpit_leather", rot, 0.01)
    plate(m @ Vector((0, 0.012, -0.013)), round_rect(0.19, 0.116, 0.01), 0.008, "cockpit_gloss", rot, 0.002)
    plate(m @ Vector((0, 0.012, -0.012)), round_rect(0.198, 0.124, 0.013), 0.01, "cockpit_metal", rot, 0.0015,
          round_rect(0.19, 0.116, 0.01))
    knob(m @ Vector((0, -0.063, -0.012)), 0.011, rot)
    buttons(m @ Vector((-0.055, -0.063, -0.013)), 3, 0.026, (0.022, 0.011), rot)
    buttons(m @ Vector((0.055, -0.063, -0.013)), 3, 0.026, (0.022, 0.011), rot)
    # Under it the climate controls and the vents.
    low = (-28, 8, 0)
    n = Matrix.Translation((0.06, 0.655, 0.335)) @ turn(low)
    plate(n @ Vector((0, 0, 0.02)), round_rect(0.26, 0.15, 0.025), 0.05, "cockpit_plastic", low, 0.008)
    vent(n @ Vector((-0.062, 0.035, -0.008)), 0.1, 0.045, low, 3, "cockpit_dark_metal")
    vent(n @ Vector((0.062, 0.035, -0.008)), 0.1, 0.045, low, 3, "cockpit_dark_metal")
    for side in (-1, 1):
        knob(n @ Vector((side * 0.095, -0.035, -0.008)), 0.017, low)
    buttons(n @ Vector((0, -0.035, -0.008)), 5, 0.028, (0.024, 0.02), low)
    vent((0.625, 0.812, 0.275), 0.075, 0.055, (-8, -8, 0), 3)
    vent((-0.6, 0.812, 0.285), 0.11, 0.05, (-8, 8, 0), 3)
    # The big handle for the passenger, which walls off the driver.
    bar = [(-0.075, 0.905, 0.36), (-0.1, 0.875, 0.29), (-0.125, 0.79, 0.235), (-0.135, 0.68, 0.19), (-0.135, 0.585, 0.09),
           (-0.135, 0.545, -0.05)]
    tube(bar, 0.024, "cockpit_leather", False, 10)
    stitches([(p.x + 0.0, p.y + 0.0235, p.z - 0.008) for p in (Vector(b) for b in spread(bar, 6))][4:])
    tube([(b[0] + 0.022, b[1] + 0.012, b[2] - 0.008) for b in bar[1:]], 0.004, "cockpit_dark_metal")
    plate((-0.4, 0.665, 0.4), round_rect(0.4, 0.12, 0.02), 0.012, "cockpit_soft", (-34, -3, 0), 0.004)
    # The console, over the plain tunnel of the model.
    box((0, 0.44, -0.12), (0.3, 0.16, 0.92), 0.03, "cockpit_leather", (-3, 0, 0), 4)
    box((0.01, 0.527, 0.05), (0.2, 0.012, 0.44), 0.005, "cockpit_dark_metal", (-3, 0, 0), 3)
    box((0, 0.55, -0.4), (0.24, 0.07, 0.34), 0.03, "cockpit_leather", (0, 0, 0), 4)
    for side in (-1, 1):
        stitches([(side * 0.09, 0.5865, z / 100) for z in range(-54, -26, 2)])
    box((0.01, 0.55, 0.1), (0.085, 0.045, 0.12), 0.02, "cockpit_leather", (0, 0, 0), 4, (0.6, 0.6))
    tube([(0.01, 0.56, 0.1), (0.01, 0.635, 0.085)], 0.009, "cockpit_metal")
    box((0.01, 0.655, 0.08), (0.05, 0.05, 0.066), 0.02, "cockpit_leather", (-8, 0, 0), 4)
    box((0.01, 0.6815, 0.079), (0.024, 0.003, 0.034), 0.0012, "cockpit_metal", (-8, 0, 0), 2)
    knob((0.01, 0.533, -0.06), 0.024, (90, 0, 0))
    for z in (-0.16,):
        ring((0.01, 0.533, z), 0.042, 0.036, 0.012, "cockpit_metal", (90, 0, 0))
        disc((0.01, 0.528, z), 0.036, 0.008, "cockpit_carpet", (90, 0, 0))
    for side in (-1, 1):
        door(side, 0.68, -0.42, 0.34, 0.86, 0.36, 0.035)
    mirror((0.0, 1.06, 0.17), 0.21, 0.052, (0.0, 1.12, 0.2))
    save("corvette_c7", steering_wheel(0.176, 0.9, (0, 180, 270), "cockpit_leather"), (0.427, 0.802, 0.222), 16.4)


challenger()
corvette()
