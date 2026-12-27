"""Builds the driver you see from the driver's seat: two arms with gloves that hold the
steering wheel, and the body and legs. Run it from the project folder with:

    blender -b --python tools/build_driver.py

It writes assets/driver/driver.glb, with the pictures of the leather and the cloth in it.
The hand is a real one (tools/driver_hand.json), bent around the rim by driver_grip.py.
An arm is built around the point where the hand holds
the wheel: X = away from the middle of the wheel, Y = up along the rim, Z = to the driver.
The body is built around the driver's eyes: X = left, Y = up, Z = forwards. In metres.
Driver (scripts/driver.gd) uses WRIST, FOREARM and UPPER_ARM too: change them together.
"""

import math
import os
import sys
import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import driver_grip  # noqa: E402

WRIST = Vector((0.0325, -0.0411, 0.0972))
FOREARM = 0.27
UPPER_ARM = 0.31
# How thick the leather of the glove is, in metres.
LEATHER = 0.0013
# The picture of the glove has this many dots on each side, and that of the cloth.
GLOVE_DOTS = 2048
CLOTH_DOTS = 512
# One picture of the cloth covers this much, in metres.
CLOTH_SIZE = 0.05
# The raised seams on the back of the open hand: from (across, along) to the same, in millimetres.
BACK_SEAMS = (((25, -99), (15, -52)), ((0, -99), (1, -46)), ((-21, -92), (-12, -50)))
# Name: colour, roughness. The glove and the cloth have pictures instead.
MATERIALS = {
    "driver_suit": ((0.15, 0.16, 0.18), 0.9),
    "driver_glove": ((1, 1, 1), 1),
    "driver_accent": ((0.42, 0.018, 0.018), 0.85),
    "driver_shoe": ((0.02, 0.02, 0.022), 0.6),
}
TO_BLENDER = Matrix.Rotation(math.radians(90), 4, "X")


def material(name):
    found = bpy.data.materials.get(name)
    if found:
        return found
    color, rough = MATERIALS[name]
    new = bpy.data.materials.new(name)
    new.use_nodes = True
    shader = next(n for n in new.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = rough
    return new


def link(mesh, name, mat):
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if mat:
        mesh.materials.append(material(mat))
    return obj


def apply(obj, angle=60):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle))
    return obj


def add_limb(bm, a, b, ra, rb, flat=1.0):
    """A round bar with round ends, thicker at one end."""
    a, b = Vector(a), Vector(b)
    way = b - a
    turned = way.to_track_quat("Z", "Y").to_matrix().to_4x4()
    steps = max(2, int(way.length / (min(ra, rb) * 0.5)))
    for i in range(steps + 1):
        t = i / steps
        r = ra + (rb - ra) * t
        place = Matrix.Translation(a + way * t) @ turned @ Matrix.Diagonal((r, r * flat, r, 1))
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1, matrix=place)


def melt(limbs, name, mat, voxel, smooth, faces):
    """Melts limbs together into one soft shape."""
    bm = bmesh.new()
    for limb in limbs:
        add_limb(bm, *limb)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = link(mesh, name, mat)
    remesh = obj.modifiers.new("remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    soften = obj.modifiers.new("smooth", "SMOOTH")
    soften.factor = 0.5
    soften.iterations = smooth
    apply(obj)
    fewer = obj.modifiers.new("fewer", "DECIMATE")
    fewer.ratio = min(1.0, faces / len(obj.data.polygons))
    return apply(obj)


def smooth_step(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def blend(points, z):
    """A smooth curve through (z, value) points."""
    for (z0, a), (z1, b) in zip(points, points[1:]):
        if z <= z1:
            return a + (b - a) * float(smooth_step(z0, z1, z))
    return points[-1][1]


def add_values(mesh, name, values):
    """Numbers for each point, which the pictures are drawn from."""
    mesh.attributes.new(name, "FLOAT_VECTOR", "POINT").data.foreach_set("vector", np.asarray(values, "f").ravel())


def get_points(mesh):
    points = np.empty(len(mesh.vertices) * 3, "f")
    mesh.vertices.foreach_get("co", points)
    return points.reshape(-1, 3)


def build_glove():
    """The hand in its glove. The values of each point: the open hand it came from (place),
    and the kind of leather: distance to the seam, how far along the finger, folds."""
    hand = driver_grip.grip(os.path.join(ROOT, "tools/driver_hand.json"), LEATHER)
    rest, posed = hand.rest, hand.skin()
    owner = np.argmax(hand.w, 1)
    # Which way is the back of the hand? The thumb looks another way than the fingers.
    mesh = bpy.data.meshes.new("rest")
    mesh.from_pydata(rest.tolist(), [], hand.faces)
    normals = np.array([v.normal for v in mesh.vertices])
    back_ways = np.tile([1.0, 0.0, 0.0], (len(hand.names), 1))
    first, last = hand.b["finger1-2"]
    thumb_way = np.cross((last - first) / np.linalg.norm(last - first), [1.0, 0.0, 0.0])
    thumb_way *= np.sign(thumb_way[1])
    for i, name in enumerate(hand.names):
        if name.startswith("finger1"):
            back_ways[i] = (
                thumb_way * 0.8 + np.array([0.45, 0, 0])
                if name != "finger1-1"
                else thumb_way * 0.5 + np.array([0.8, 0, 0])
            )
        back_ways[i] /= np.linalg.norm(back_ways[i])
    ways = hand.w @ back_ways
    up = (normals * ways).sum(1)
    # How far along the hand, on through each finger. The weights keep it smooth at the joints.
    along = np.zeros(len(rest))
    crease = np.full(len(rest), 1.0)
    before = 0.0
    for i, name in enumerate(hand.names):
        if not name.startswith("finger"):
            along += hand.w[:, i] * -rest[:, 2]
            continue
        a, b = hand.b[name]
        length = np.linalg.norm(b - a)
        before = -a[2] if name.endswith("1") else before
        part = (rest - a) @ (b - a) / length
        along += hand.w[:, i] * (before + part)
        before += length
        mine = owner == i
        crease[mine] = np.minimum(np.abs(part), np.abs(length - part) if not name.endswith("3") else 1.0)[mine]
    mesh = bpy.data.meshes.new("glove")
    mesh.from_pydata(posed.tolist(), [], hand.faces)
    add_values(mesh, "place", rest)
    add_values(mesh, "kind", np.stack([up, along, crease], 1))
    glove = link(mesh, "glove", "driver_glove")
    # Leather bridges the small dents of the skin and the nails.
    soften = glove.modifiers.new("soften", "SMOOTH")
    soften.factor, soften.iterations = 0.5, 2
    finer = glove.modifiers.new("finer", "SUBSURF")
    finer.levels = 1
    apply(glove, 180)
    mesh = glove.data
    points = get_points(mesh)
    out = np.array([v.normal for v in mesh.vertices])
    points += out * (LEATHER + 0.0004)
    # Folds where the leather is pushed together: at the thumb, the wrist and the palm.
    for i, p in enumerate(points):
        z = p[2] - WRIST.z
        loose = float(smooth_step(-0.062, -0.02, z)) * 0.0011
        fold = noise.noise(Vector((p[0] * 26, p[1] * 26 + p[2] * 45, p[2] * 95)))
        points[i] += out[i] * loose * (abs(fold) * 2.4 - 0.5)
    # Nothing goes into the rim.
    far = np.hypot(points[:, 0], points[:, 2])
    inside = far < driver_grip.RIM
    points[inside] *= np.stack([driver_grip.RIM / far, np.ones(len(far)), driver_grip.RIM / far], 1)[inside]
    mesh.vertices.foreach_set("co", points.ravel())
    cut = bmesh.new()
    cut.from_mesh(mesh)
    bmesh.ops.delete(cut, geom=[v for v in cut.verts if v.co.z > WRIST.z + 0.022], context="VERTS")
    cut.to_mesh(mesh)
    cut.free()
    return glove


def loft(rings, name, mat, size=(1.0, 1.0)):
    """A tube through rings of points, with a picture that fits around it."""
    rings = np.asarray(rings)
    bm = bmesh.new()
    grid = [[bm.verts.new(p) for p in ring] for ring in rings]
    layer = bm.loops.layers.uv.new("UVMap")
    n = len(rings[0])
    around = max(1, round(np.linalg.norm(rings - np.roll(rings, 1, 1), axis=2).sum(1).mean() / size[0]))
    lengths = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings, axis=0), axis=2).mean(1))] / size[1]
    for i, (a, b) in enumerate(zip(grid, grid[1:])):
        for j in range(n):
            face = bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
            for corner, (u, v) in zip(face.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                corner[layer].uv = (u / n * around, lengths[v])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return apply(link(mesh, name, mat), 180)


def get_ways(n):
    turns = math.tau * np.arange(n) / n
    return np.stack([np.cos(turns), np.sin(turns)], 1)


def measure(points, z, n):
    """How thick the hand is around the wrist, in n directions."""
    near = points[np.abs(points[:, 2] - z) < 0.006] - np.array(WRIST)
    ways = get_ways(n)
    sizes = np.array([np.max(near[:, :2] @ way) for way in ways])
    return sizes


def build_cuff(glove, n=64):
    """The end of the glove, over the sleeve, with a strap round the wrist."""
    points = get_points(glove.data)
    # The strap pulls the glove tight here.
    waist = [WRIST.z + z for z in (-0.012, -0.004, 0.004, 0.012)]
    fits = [measure(points, z, n) for z in waist]
    ways = get_ways(n)
    rows, values = [], []
    zs = np.r_[np.linspace(-0.004, 0.078, 46), 0.0795, 0.079, 0.074, 0.05]
    for i, z in enumerate(zs):
        slot = np.clip((z + 0.012) / 0.008, 0, 2.999)
        k = int(slot)
        fit = fits[k] * (1 - slot + k) + fits[k + 1] * (slot - k)
        flare = 0.0365 + 0.0075 * float(smooth_step(0.012, 0.075, z))
        open_ = float(smooth_step(0.008, 0.042, z))
        size = (fit + 0.0004 + 0.001 * float(smooth_step(0, 0.012, z))) * (1 - open_) + np.array(
            [flare, flare * 0.94]
        ) @ np.abs(ways.T) ** 2 * open_
        for j, (x, y) in enumerate(ways):
            fold = noise.noise(Vector((x * 2.2 + z * 18, y * 2.2, z * 42 + 3)))
            size[j] += (
                (abs(fold) * 2 - 0.45)
                * 0.0022
                * float(smooth_step(0.0, 0.03, z))
                * (1 - 0.6 * float(smooth_step(0.05, 0.078, z)))
            )
        size -= [0, 0.0009, 0.0024, 0.003][max(0, i - 46)] if i >= 46 else 0
        rows.append(np.c_[ways * size[:, None], np.full(n, z)] + np.array(WRIST))
        values += [(1.0, z, j / n) for j in range(n)]
    cuff = loft(rows, "cuff", "driver_glove")
    add_values(cuff.data, "place", np.concatenate(rows))
    add_values(cuff.data, "kind", values)
    # The strap is a band with round edges, and a loose end that lies on top of itself.
    rows, values = [], []
    for side, high in (
        (-0.0085, 0.0),
        (-0.0078, 0.0013),
        (-0.006, 0.0018),
        (0, 0.002),
        (0.006, 0.0018),
        (0.0078, 0.0013),
        (0.0085, 0.0),
    ):
        z = 0.001 + side
        slot = np.clip((z + 0.012) / 0.008, 0, 2.999)
        k = int(slot)
        fit = fits[k] * (1 - slot + k) + fits[k + 1] * (slot - k)
        lap = np.array(
            [float(smooth_step(0.02, 0.028, j / n) * (1 - smooth_step(0.3, 0.301, j / n))) for j in range(n)]
        )
        size = fit + 0.0014 + high + lap * 0.0014 * min(1, high / 0.0013)
        rows.append(np.c_[ways * size[:, None], np.full(n, z)] + np.array(WRIST))
        values += [(2.0, side, j / n) for j in range(n)]
    strap = loft(rows, "strap", "driver_glove")
    add_values(strap.data, "place", np.concatenate(rows))
    add_values(strap.data, "kind", values)
    return [cuff, strap]


def add_folds(ways, zs, seed=3):
    """The folds of a sleeve: curved creases that run part of the way round the arm and get
    thinner at their ends. Most are at the wrist and in the elbow. Gives heights in metres."""
    chance = np.random.default_rng(seed)
    turn = np.arctan2(ways[:, 1], ways[:, 0])[None, :]
    z = np.asarray(zs)[:, None]
    height = np.zeros((len(zs), len(ways)))
    # Middle and spread along the arm, how many, how high and how wide.
    for middle, spread, count, high, wide in (
        (0.1, 0.035, 15, 0.0034, 0.0075),
        (FOREARM, 0.055, 26, 0.0056, 0.0105),
        (0.18, 0.05, 9, 0.0026, 0.011),
        (0.44, 0.08, 14, 0.0036, 0.014),
    ):
        for _ in range(count):
            spot, side = chance.normal(middle, spread), chance.uniform(-math.pi, math.pi)
            half, lean, bow = chance.uniform(0.7, 1.7), chance.normal(0, 0.016), chance.normal(0, 0.009)
            size, thin = high * chance.uniform(0.5, 1.15), wide * chance.uniform(0.7, 1.3)
            t = (np.mod(turn - side + math.pi, math.tau) - math.pi) / half
            off = (z - spot - lean * t - bow * t * t) / (thin * (1 - 0.35 * np.abs(np.clip(t, -1, 1))))
            fade = np.clip(1 - t * t, 0, 1) ** 1.2
            # One side is steeper than the other, and there is a valley next to it.
            ridge = np.exp(-(np.where(off > 0, off * 1.5, off) ** 2)) - 0.5 * np.exp(-((off - 1.7) ** 2))
            height += size * fade * ridge
    # Many folds on top of each other don't get much higher.
    return np.tanh(height / 0.009) * 0.009


def build_sleeve(n=60, count=150):
    whole = FOREARM + UPPER_ARM
    thick = [
        (0.045, 0.0335),
        (0.085, 0.0405),
        (0.15, 0.049),
        (0.22, 0.052),
        (FOREARM, 0.051),
        (0.36, 0.057),
        (0.46, 0.065),
        (whole, 0.075),
    ]
    ways, zs = get_ways(n), np.linspace(0.045, whole, count)
    folds = add_folds(ways, zs) * smooth_step(0.072, 0.1, zs)[:, None]
    rows = []
    for z, fold in zip(zs, folds):
        soft = np.array([noise.noise(Vector((x * 1.5, y * 1.5, z * 14))) for x, y in ways]) * 0.0022
        rows.append(np.c_[ways * (blend(thick, z) + fold + soft)[:, None] * [1, 0.95], np.full(n, z)] + np.array(WRIST))
    simple = np.array(rows)
    sleeve = loft(simple, "sleeve", "driver_suit", (CLOTH_SIZE, CLOTH_SIZE))
    # A coloured band along the outside, sewn onto the cloth.
    middles = simple.mean(1, keepdims=True)
    way = simple - middles
    raised = simple + way / np.linalg.norm(way, axis=2, keepdims=True) * 0.0011
    band = [
        simple[:, 9],
        raised[:, 9] * 0.85 + raised[:, 10] * 0.15,
        raised[:, 10],
        raised[:, 11],
        raised[:, 12],
        raised[:, 13] * 0.85 + raised[:, 12] * 0.15,
        simple[:, 13],
    ]
    bm = bmesh.new()
    layer = bm.loops.layers.uv.new("UVMap")
    grid = [[bm.verts.new(p) for p in line] for line in band]
    lengths = np.r_[0, np.cumsum(np.linalg.norm(np.diff(simple, axis=0), axis=2).mean(1))] / CLOTH_SIZE
    for i in range(len(simple) - 1):
        for j in range(len(band) - 1):
            face = bm.faces.new((grid[j][i], grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1]))
            for corner, (u, v) in zip(face.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                corner[layer].uv = (u * 0.12, lengths[v])
    mesh = bpy.data.meshes.new("band")
    bm.to_mesh(mesh)
    bm.free()
    return [sleeve, apply(link(mesh, "band", "driver_accent"), 180)]


def value_noise(points, seed=0):
    """Smooth random numbers from 0 to 1 for points in space, about one bump for each unit."""
    cell = np.floor(points).astype(np.int64)
    part = points - cell
    part = part * part * (3 - 2 * part)
    total = np.zeros(len(points), "f")
    for corner in np.ndindex(2, 2, 2):
        share = np.prod(np.where(corner, part, 1 - part), axis=1)
        total += share * get_random(cell + corner, seed)
    return total


def get_random(cells, seed):
    mixed = (cells[:, 0] * 73856093) ^ (cells[:, 1] * 19349663) ^ (cells[:, 2] * 83492791) ^ (seed * 2654435)
    mixed = (mixed ^ (mixed >> 13)) * 1274126177 & 0x7FFFFFFF
    return ((mixed ^ (mixed >> 16)) & 0xFFFF).astype("f") / 65535


def leather_grain(points):
    """The small bumps of leather with creases between them: 0 in a crease, 1 on a bump."""
    cell = np.floor(points).astype(np.int64)
    near = np.full(len(points), 9.0, "f")
    second = near.copy()
    for step in np.ndindex(3, 3, 3):
        other = cell + np.array(step) - 1
        spot = other + np.stack([get_random(other, k) for k in (1, 2, 3)], 1)
        far = ((points - spot) ** 2).sum(1).astype("f")
        second = np.where(far < near, near, np.minimum(second, far))
        near = np.minimum(near, far)
    return np.clip((np.sqrt(second) - np.sqrt(near)) * 2.2, 0, 1)


def spread_out(picture, full, steps=10):
    """Colours the dots next to each piece too, so no edge shows in the game."""
    picture, full = picture.copy(), full.copy()
    for _ in range(steps):
        total, count = np.zeros_like(picture), np.zeros(full.shape, "f")
        for axis, way in ((0, 1), (0, -1), (1, 1), (1, -1)):
            there = np.roll(full, way, axis)
            total += np.roll(picture, way, axis) * there[..., None]
            count += there
        new = ~full & (count > 0)
        picture[new] = total[new] / count[new][:, None]
        full |= new
    return picture


def to_normals(height, dot):
    """Turns heights into a normal map. Both are in millimetres; row 0 is the bottom."""
    x = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) / (2 * dot)
    y = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) / (2 * dot)
    way = np.stack([-x, -y, np.ones_like(x)], -1)
    return way / np.linalg.norm(way, axis=-1, keepdims=True) * 0.5 + 0.5


def save_picture(name, dots, is_color):
    """Row 0 is the bottom. Colours come in as real brightness."""
    size = dots.shape[0]
    image = bpy.data.images.new(name, size, size, alpha=False)
    image.colorspace_settings.name = "sRGB" if is_color else "Non-Color"
    dots = np.clip(dots, 0, 1)
    if is_color:
        dots = np.where(dots < 0.0031308, dots * 12.92, 1.055 * np.maximum(dots, 0.0031308) ** (1 / 2.4) - 0.055)
    image.pixels.foreach_set(np.concatenate([dots, np.ones((size, size, 1))], -1).astype("f").ravel())
    image.file_format = "PNG"
    image.pack()
    return image


def use_pictures(name, color, normal, rough, strength=1.0):
    mat = material(name)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")

    def add(image):
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        return node

    if color:
        links.new(add(color).outputs["Color"], shader.inputs["Base Color"])
    bend = nodes.new("ShaderNodeNormalMap")
    bend.inputs["Strength"].default_value = strength
    links.new(add(normal).outputs["Color"], bend.inputs["Color"])
    links.new(bend.outputs["Normal"], shader.inputs["Normal"])
    if rough:
        # The game reads roughness from green.
        apart = nodes.new("ShaderNodeSeparateColor")
        links.new(add(rough).outputs["Color"], apart.inputs["Color"])
        links.new(apart.outputs["Green"], shader.inputs["Roughness"])


def measure_seam(glove):
    """The first value of kind says how much the glove faces the back of the hand. The seam runs
    where that is 0: this turns the value into the distance to it, in metres."""
    mesh = glove.data
    mesh.calc_loop_triangles()
    place, kind = np.empty((len(mesh.vertices), 3), "f"), np.empty((len(mesh.vertices), 3), "f")
    for name, data in (("place", place), ("kind", kind)):
        flat = np.empty(data.size, "f")
        mesh.attributes[name].data.foreach_get("vector", flat)
        data[:] = flat.reshape(-1, 3)
    starts, ends = [], []
    for triangle in mesh.loop_triangles:
        cuts = []
        for i in range(3):
            a, b = triangle.vertices[i], triangle.vertices[(i + 1) % 3]
            if (kind[a, 0] > 0) != (kind[b, 0] > 0):
                t = kind[a, 0] / (kind[a, 0] - kind[b, 0])
                cuts.append(place[a] + (place[b] - place[a]) * t)
        if len(cuts) == 2:
            starts.append(cuts[0])
            ends.append(cuts[1])
    starts, ends = np.array(starts), np.array(ends)
    way = ends - starts
    size = np.maximum((way**2).sum(1), 1e-12)
    for i, p in enumerate(place):
        t = np.clip(((p - starts) * way).sum(1) / size, 0, 1)
        near = np.sqrt((((starts + way * t[:, None]) - p) ** 2).sum(1).min())
        kind[i, 0] = math.copysign(near, kind[i, 0])
    mesh.attributes["kind"].data.foreach_set("vector", kind.ravel())


def draw_glove(glove):
    """Unfolds the glove and draws its leather, seams and stitches."""
    bpy.ops.object.select_all(action="DESELECT")
    glove.select_set(True)
    bpy.context.view_layer.objects.active = glove
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh, size = glove.data, GLOVE_DOTS
    mesh.calc_loop_triangles()
    count = len(mesh.loop_triangles)
    corners, loops = np.empty(count * 3, "i"), np.empty(count * 3, "i")
    mesh.loop_triangles.foreach_get("vertices", corners)
    mesh.loop_triangles.foreach_get("loops", loops)
    uv = np.empty(len(mesh.loops) * 2, "f")
    mesh.uv_layers.active.data.foreach_get("uv", uv)
    spots = uv.reshape(-1, 2)[loops].reshape(-1, 3, 2) * size - 0.5
    values = []
    for name in ("place", "kind"):
        data = np.empty(len(mesh.vertices) * 3, "f")
        mesh.attributes[name].data.foreach_get("vector", data)
        values.append(data.reshape(-1, 3))
    values = np.concatenate(values, 1)[corners].reshape(-1, 3, 6)
    points = get_points(mesh)[corners].reshape(-1, 3, 3)
    real = np.linalg.norm(np.cross(points[:, 1] - points[:, 0], points[:, 2] - points[:, 0]), axis=1).sum()
    e, f = spots[:, 1] - spots[:, 0], spots[:, 2] - spots[:, 0]
    turned = e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]
    dot = math.sqrt(real / np.abs(turned).sum()) * 1000
    print("One dot of the glove is %.3f mm" % dot)
    found, full = np.zeros((size, size, 6), "f"), np.zeros((size, size), bool)
    for spot, value, twice in zip(spots, values, turned):
        if abs(twice) < 1e-9:
            continue
        low = np.maximum(np.floor(spot.min(0)).astype(int), 0)
        high = np.minimum(np.ceil(spot.max(0)).astype(int) + 1, size)
        x, y = np.meshgrid(np.arange(low[0], high[0]), np.arange(low[1], high[1]))
        dx, dy = x - spot[0, 0], y - spot[0, 1]
        e, f = spot[1] - spot[0], spot[2] - spot[0]
        b = (dx * f[1] - dy * f[0]) / twice
        c = (dy * e[0] - dx * e[1]) / twice
        ok = (b >= -0.01) & (c >= -0.01) & (b + c <= 1.01)
        found[y[ok], x[ok]] = value[0] + b[ok][:, None] * (value[1] - value[0]) + c[ok][:, None] * (value[2] - value[0])
        full[y[ok], x[ok]] = True
    height, color, rough = draw_leather(found[full])
    pictures = np.zeros((size, size, 5), "f")
    pictures[full] = np.c_[height, color, rough]
    pictures = spread_out(pictures, full)
    white = np.ones((size, size))
    use_pictures(
        "driver_glove",
        save_picture("glove_color", pictures[..., 1:4], True),
        save_picture("glove_normal", to_normals(pictures[..., 0], dot), False),
        save_picture("glove_rough", np.stack([white, pictures[..., 4], white * 0], -1), False),
    )


def draw_leather(values):
    """Height in millimetres, colour and roughness for each dot of the glove."""
    place, kind = values[:, :3] * 1000, values[:, 3:]
    is_strap, is_cuff = kind[:, 0] > 1.5, (kind[:, 0] > 0.5) & (kind[:, 0] < 1.5)
    is_hand = ~is_strap & ~is_cuff
    seam, along, crease = kind[:, 0] * 1000, kind[:, 1] * 1000, kind[:, 2] * 1000

    def bump(x, wide):
        return np.exp(-((x / wide) ** 2))

    grain = leather_grain(place / 1.25)
    soft = value_noise(place / 9, 5)
    fuzz = value_noise(place / 0.45, 7)
    # The back is smooth leather, the inside is suede.
    suede = smooth_step(0.15, -0.15, seam) * is_hand
    height = (grain * 0.085) * (1 - suede) + (fuzz * 0.05 + value_noise(place / 1.6, 9) * 0.05) * suede
    leather = np.array([0.036, 0.036, 0.04])
    color = np.outer((0.72 + 0.5 * grain) * (0.8 + 0.4 * soft), leather)
    inside = np.outer((0.72 + 0.35 * fuzz) * (0.8 + 0.4 * soft), [0.15, 0.152, 0.158])
    color = color * (1 - suede[:, None]) + inside * suede[:, None]
    rough = (0.62 - 0.14 * grain + 0.12 * soft) * (1 - suede) + 0.96 * suede
    # The seam between them runs along the sides of the fingers.
    height += is_hand * (0.5 * bump(seam, 0.75) - 0.22 * bump(np.abs(seam) - 1.35, 0.4))
    # Stretch folds over the knuckles, and creases inside the joints.
    folds = is_hand * smooth_step(2.0, 4.5, seam) * bump(crease, 6.5) * (kind[:, 2] < 0.5)
    height += folds * 0.34 * np.cos(math.tau * crease / 2.7)
    color *= (1 - 0.3 * folds * (0.5 - 0.5 * np.cos(math.tau * crease / 2.7)))[:, None]
    height -= is_hand * smooth_step(-1.5, -4.0, seam) * 0.45 * bump(crease, 0.8)

    def sew(off, run, where, thread, step=3.1):
        """A row of stitches."""
        nonlocal height, color, rough
        t = np.mod(run / step, 1.0)
        on = where * smooth_step(0.0, 0.1, t) * smooth_step(0.72, 0.62, t)
        shape = on * np.clip(1 - (off / 0.42) ** 2, 0, 1)
        holes = where * bump(off, 0.45) * bump(np.minimum(np.abs(t - 0.86), 1 - np.abs(t - 0.86)), 0.08)
        height += 0.3 * np.sqrt(shape) - 0.2 * holes - 0.1 * where * bump(off, 0.8) * (1 - on)
        share = np.clip(shape * 3, 0, 1)[:, None]
        color = color * (1 - share) * (1 - 0.6 * holes[:, None]) + np.array(thread) * share
        rough = rough * (1 - share[:, 0]) + 0.7 * share[:, 0]

    red, grey = (0.4, 0.016, 0.016), (0.2, 0.2, 0.21)
    sew(seam - 2.3, along, is_hand, red)
    # Three raised seams on the back of the hand, from between the fingers towards the wrist.
    for start, end in BACK_SEAMS:
        t = (place[:, 2] - start[1]) / (end[1] - start[1])
        off = place[:, 1] - (start[0] + (end[0] - start[0]) * t)
        where = is_hand * smooth_step(4.0, 6.0, seam) * smooth_step(0.0, 0.03, t) * smooth_step(1.0, 0.97, t)
        height += where * (0.75 * bump(off, 0.8) - 0.25 * bump(np.abs(off) - 1.5, 0.5))
        color *= (1 - 0.45 * where * bump(np.abs(off) - 1.5, 0.5))[:, None]
        sew(off - 2.2, place[:, 2], where, (0.09, 0.09, 0.095), 2.8)
    # The cuff: a red edge with stitches, and one seam along the arm.
    z, turn = (kind[:, 1] - WRIST.z) * 1000, kind[:, 2]
    z = np.where(is_cuff, place[:, 2] - WRIST.z * 1000, 0)
    edge = is_cuff * smooth_step(73.6, 73.9, z)
    height += edge * 0.35 + is_cuff * -0.25 * bump(z - 73.2, 0.5)
    color = color * (1 - edge[:, None]) + np.outer(0.75 + 0.4 * fuzz, red) * edge[:, None]
    rough = rough * (1 - edge) + 0.85 * edge
    circle = turn * 280
    sew(z - 71.0, circle, is_cuff, grey)
    sew(z - 68.2, circle, is_cuff, grey)
    sew((turn - 0.2) * 280, z, is_cuff * (z > 14) * (z < 67), red)
    # The strap is woven, with a sewn border and a rubber end.
    side = kind[:, 1] * 1000
    ribs = 0.5 + 0.5 * np.cos(math.tau * side / 1.15)
    weave = 0.5 + 0.5 * np.cos(math.tau * turn * 190 / 0.9)
    rubber = is_strap * smooth_step(0.2, 0.202, turn) * smooth_step(0.302, 0.3, turn)
    cloth = is_strap * (1 - rubber)
    height = (
        height * ~is_strap
        + cloth * (0.12 * ribs + 0.05 * weave)
        + rubber * (0.4 + 0.2 * smooth_step(0.2, 0.7, 0.5 + 0.5 * np.cos(math.tau * turn * 190 / 2.6)) * (turn > 0.232))
    )
    color = (
        color * ~is_strap[:, None]
        + np.outer(cloth * (0.6 + 0.5 * ribs * weave), (0.045, 0.046, 0.05))
        + np.outer(rubber, (0.03, 0.03, 0.033))
    )
    line = (rubber * smooth_step(0.216, 0.217, turn) * smooth_step(0.226, 0.225, turn))[:, None]
    color = color * (1 - line) + np.array(red) * line
    rough = rough * ~is_strap + cloth * 0.85 + rubber * 0.5
    sew(np.abs(side) - 6.3, turn * 190, cloth, grey, 2.6)
    # Folds are a little darker inside.
    return height, np.clip(color, 0, 1), np.clip(rough, 0.3, 1)


def draw_cloth():
    """The cloth of the suit: a twill of small threads that fits together on all sides."""
    size, threads = CLOTH_DOTS, 48
    y, x = np.mgrid[0:size, 0:size] * threads / size
    column, row = np.floor(x).astype(int), np.floor(y).astype(int)
    over = np.mod(column + row, 4) < 2
    across, up = np.mod(x, 1) - 0.5, np.mod(y, 1) - 0.5
    height = np.where(
        over,
        np.cos(across * math.pi) * (0.8 + 0.2 * np.cos(up * math.pi)),
        np.cos(up * math.pi) * (0.8 + 0.2 * np.cos(across * math.pi)),
    )
    chance = np.random.default_rng(4)
    tone = np.where(over, chance.random(threads)[column % threads], chance.random(threads)[row % threads])
    look = (0.88 + 0.12 * height) * (0.95 + 0.1 * tone)
    dot = CLOTH_SIZE * 1000 / size
    color = save_picture("cloth_color", look[..., None] * np.array([0.17, 0.18, 0.2]), True)
    normal = save_picture("cloth_normal", to_normals(height * 0.09, dot), False)
    use_pictures("driver_suit", color, normal, None)
    use_pictures("driver_accent", None, normal, None)


def shade(arm):
    """Darkens places that little light reaches, like between the fingers."""
    mesh = arm.data
    mesh.color_attributes.new("Shade", "FLOAT_COLOR", "POINT")
    mesh.color_attributes.active_color = mesh.color_attributes["Shade"]
    mesh.color_attributes.render_color_index = 0
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.17, minor_radius=driver_grip.RIM, major_segments=96, location=(-0.17, 0, 0)
    )
    rim = bpy.context.object
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 96
    scene.world = bpy.data.worlds.new("light")
    scene.world.light_settings.distance = 0.05
    scene.render.bake.target = "VERTEX_COLORS"
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    bpy.data.objects.remove(rim)
    values = np.empty(len(mesh.vertices) * 4, "f")
    data = mesh.color_attributes["Shade"].data
    data.foreach_get("color", values)
    light = np.clip(values.reshape(-1, 4)[:, :1], 0, 1)
    data.foreach_set(
        "color", np.concatenate([np.repeat(0.3 + 0.7 * light, 3, 1), np.ones_like(light)], 1).astype("f").ravel()
    )


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = joined.data.name = name
    return joined


def build_arm():
    glove = build_glove()
    measure_seam(glove)
    glove = join([glove] + build_cuff(glove), "glove")
    draw_glove(glove)
    draw_cloth()
    arm = join([glove] + build_sleeve(), "Arm")
    for name in ("place", "kind"):
        arm.data.attributes.remove(arm.data.attributes[name])
    shade(arm)
    return arm


def add_arm(shape, side):
    """side is 1 for the right arm, and -1 for the left one, which is its mirror image."""
    letter = "R" if side > 0 else "L"
    arm = bpy.data.objects.new("Arm" + letter, shape.data.copy())
    arm.data.name = arm.name
    bpy.context.collection.objects.link(arm)
    names = ("Hand" + letter, "Lower" + letter, "Upper" + letter)
    groups = [arm.vertex_groups.new(name=n) for n in names]
    for v in arm.data.vertices:
        z = v.co.z - WRIST.z
        lower = float(smooth_step(-0.02, 0.035, z))
        upper = float(smooth_step(FOREARM - 0.07, FOREARM + 0.07, z))
        for group, share in zip(groups, (1 - lower, lower * (1 - upper), upper)):
            if share > 0.001:
                group.add([v.index], share, "REPLACE")
    if side < 0:
        arm.data.transform(Matrix.Diagonal((-1, 1, 1, 1)))
        arm.data.flip_normals()
    arm.data.transform(TO_BLENDER)
    bones = bpy.data.armatures.new("Skeleton" + letter)
    rig = bpy.data.objects.new("Skeleton" + letter, bones)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, near, far in ((names[2], FOREARM + UPPER_ARM, FOREARM), (names[1], FOREARM, 0.0), (names[0], 0.0, -0.09)):
        bone = bones.edit_bones.new(name)
        start = Vector((WRIST.x * side, WRIST.y, WRIST.z))
        bone.head = TO_BLENDER @ (start + Vector((0, 0, near)))
        bone.tail = TO_BLENDER @ (start + Vector((0, 0, far)))
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.parent = rig
    arm.modifiers.new("rig", "ARMATURE").object = rig


def build_body():
    limbs = []
    # Chest, belly and hips.
    limbs += [
        ((0.09, -0.27, -0.09), (-0.09, -0.27, -0.09), 0.12, 0.12),
        ((0.07, -0.45, -0.07), (-0.07, -0.45, -0.07), 0.115, 0.115),
        ((0, -0.27, -0.09), (0, -0.6, -0.05), 0.125, 0.13),
        ((0.085, -0.62, -0.03), (-0.085, -0.62, -0.03), 0.125, 0.125),
    ]
    shoes = []
    for s in (-1, 1):
        hip, knee, ankle = (s * 0.1, -0.61, 0.0), (s * 0.165, -0.47, 0.44), (s * 0.12, -0.79, 0.78)
        limbs += [
            ((s * 0.12, -0.24, -0.09), (s * 0.2, -0.24, -0.08), 0.085, 0.075),
            (hip, knee, 0.098, 0.066),
            (knee, ankle, 0.066, 0.045),
        ]
        shoes += [
            (ankle, (s * 0.12, -0.83, 0.79), 0.044, 0.04),
            ((s * 0.12, -0.84, 0.77), (s * 0.12, -0.76, 0.93), 0.036, 0.034),
        ]
    suit = melt(limbs, "suit", "driver_suit", 0.007, 6, 9000)
    for v in suit.data.vertices:
        p = v.co
        crease = abs(noise.noise(Vector((p.x * 9, p.y * 16, p.z * 15)))) * 1.4 + noise.noise(p * 24) * 0.4 - 0.4
        v.co = p + v.normal * crease * 0.011
    apply(suit)
    body = join([suit, melt(shoes, "shoes", "driver_shoe", 0.006, 5, 1600)], "Body")
    body.data.transform(TO_BLENDER)
    # The same cloth as the sleeves.
    layer = body.data.uv_layers.new(name="UVMap")
    for face in body.data.polygons:
        flat = max(range(3), key=lambda i: abs(face.normal[i]))
        for i in face.loop_indices:
            p = body.data.vertices[body.data.loops[i].vertex_index].co / CLOTH_SIZE
            layer.data[i].uv = (p.x if flat != 0 else p.y, p.z if flat != 2 else p.y)


bpy.ops.wm.read_factory_settings(use_empty=True)
right = build_arm()
add_arm(right, 1)
add_arm(right, -1)
bpy.data.objects.remove(right)
build_body()
bpy.ops.export_scene.gltf(
    filepath=os.path.join(ROOT, "assets/driver/driver.glb"),
    export_format="GLB",
    export_animations=False,
    export_vertex_color="ACTIVE",
)
print("Built driver", sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"), "faces")
