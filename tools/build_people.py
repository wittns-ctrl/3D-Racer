"""Builds the people beside the road: spectators and walkers. Run it from the project
folder with:

    blender -b --python tools/build_people.py

It writes assets/people/people.glb with five people, each at three levels of detail:
Man_0 (close by), Man_1, Man_2 (far away) and so on. X = left, Y = up, Z = forwards.

All of them stand in the same pose and have the same JOINTS, so one set of movements fits
everybody. people_poses.gd has the same joints: change both together. Colours, faces and
prints are drawn by shaders/people.gdshader. Every point tells it two things:
UV = (which part of the clothes, how light), UV2 = (its two bones, weight of the second).
"""
import math
import os
import random
import bpy
import bmesh
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TO_BLENDER = Matrix.Rotation(math.radians(90), 4, "X")

# Bones and where they turn. Left is +X. The right side is the mirror image.
HIPS, SPINE, CHEST, HEAD, ARM_L, FORE_L, ARM_R, FORE_R, LEG_L, SHIN_L, LEG_R, SHIN_R, FOOT_L, FOOT_R = range(14)
JOINTS = {
    "spine": Vector((0, 1.02, -0.01)), "chest": Vector((0, 1.22, -0.02)), "neck": Vector((0, 1.47, -0.015)),
    "shoulder": Vector((0.18, 1.41, -0.02)), "elbow": Vector((0.25, 1.13, -0.03)), "wrist": Vector((0.285, 0.885, 0.01)),
    "hip": Vector((0.09, 0.93, 0.0)), "knee": Vector((0.1, 0.5, 0.01)), "ankle": Vector((0.105, 0.09, -0.02)),
}
SKIN, HAIR, TOP, LEGS, SHOES, EXTRA = range(6)
# Faces for each part at the closest level of detail.
FACES = {"head": 520, "hair": 260, "top": 760, "legs": 520, "shoe": 90, "hand": 150, "arm": 110, "extra": 60}
LEVELS = (1.0, 0.24, 0.055)


def mirror(p):
    return Vector((-p.x, p.y, p.z))


def blob(bm, c, r, turn=None, fine=3):
    place = Matrix.Translation(Vector(c)) @ (turn or Matrix.Identity(4)) @ Matrix.Diagonal((*r, 1))
    bmesh.ops.create_icosphere(bm, subdivisions=fine, radius=1, matrix=place)


def limb(bm, a, b, ra, rb, flat=1.0):
    a, b = Vector(a), Vector(b)
    way = b - a
    steps = max(3, int(way.length / (min(ra, rb) * 0.45)))
    for i in range(steps + 1):
        t = i / steps
        r = ra + (rb - ra) * t
        blob(bm, a + way * t, (r, r, r * flat), None, 2)


def melt(bm, voxel, smooth, folds=0.0, seed=0.0, hem=None):
    """Melts the blobs into one soft skin, with the folds of cloth."""
    mesh = bpy.data.meshes.new("part")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("part", mesh)
    bpy.context.collection.objects.link(obj)
    remesh = obj.modifiers.new("remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    soften = obj.modifiers.new("smooth", "SMOOTH")
    soften.factor = 0.5
    soften.iterations = smooth
    convert(obj)
    if folds:
        for v in obj.data.vertices:
            p = v.co
            n = noise.noise(Vector((p.x * 9 + seed, p.y * 17, p.z * 9)))
            n += 0.6 * noise.noise(Vector((p.x * 22, p.y * 9 + seed, p.z * 22)))
            v.co = p + v.normal * n * folds
    if hem:
        # Cloth ends in a straight line.
        for v in obj.data.vertices:
            v.co.y = max(v.co.y, hem)
    return obj


def simpler(obj, faces):
    """A copy with fewer faces."""
    copy = obj.copy()
    copy.data = obj.data.copy()
    bpy.context.collection.objects.link(copy)
    fewer = copy.modifiers.new("fewer", "DECIMATE")
    fewer.ratio = min(1.0, faces / len(copy.data.polygons))
    convert(copy)
    return copy


def convert(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.convert(target="MESH")


def share(p, a, b, soft):
    """0 before the joint, 1 after it: how far p is along a -> b."""
    way = (b - a).normalized()
    return min(max((p - a).dot(way) / soft * 0.5 + 0.5, 0.0), 1.0)


def off_arm(p):
    """How far p is from the bones of the left arm."""
    near = 9.0
    for a, b in ((JOINTS["shoulder"], JOINTS["elbow"]), (JOINTS["elbow"], JOINTS["wrist"])):
        t = min(max((p - a).dot(b - a) / (b - a).length_squared, 0.0), 1.0)
        near = min(near, (p - a - (b - a) * t).length)
    return near


def bones_of(p, kind):
    """The two bones that move this point, and the weight of the second."""
    left = p.x > 0
    q = p if left else mirror(p)
    j = JOINTS
    arm, fore = (ARM_L, FORE_L) if left else (ARM_R, FORE_R)
    leg, shin, foot = (LEG_L, SHIN_L, FOOT_L) if left else (LEG_R, SHIN_R, FOOT_R)
    if kind == "shoe":
        return foot, foot, 0.0
    if kind in ("legs", "skirt"):
        if q.y < 0.2:
            return shin, foot, share(q, j["ankle"] + Vector((0, 0.06, 0)), j["ankle"] - Vector((0, 0.1, 0)), 0.08)
        if q.y < 0.7:
            return leg, shin, share(q, j["knee"], j["ankle"], 0.12)
        # Near the middle, cloth follows the hips more than the leg.
        w = min(max((1.0 - q.y) / 0.16, 0.0), 1.0) * min(max(q.x / 0.05 + 0.35, 0.0), 1.0)
        return HIPS, leg, w
    if kind == "hand":
        return fore, fore, 0.0
    if kind in ("head", "hair"):
        return CHEST, HEAD, min(max((q.y - 1.43) / 0.09, 0.0), 1.0)
    # Everything with sleeves: is it the arm or the body?
    along = (j["elbow"] - j["shoulder"]).normalized()
    out = (q - j["shoulder"]).dot(along)
    side = q.x - (0.155 + max(0.0, 1.41 - q.y) * 0.12)
    if kind == "arm" or (side > -0.05 and out > -0.09 and (out < 0.1 or off_arm(q) < 0.078)):
        if out > 0.17:
            return arm, fore, share(q, j["elbow"], j["wrist"], 0.1)
        w = 1.0 if kind == "arm" else min(max((side + 0.05) / 0.11, 0.0), 1.0)
        w = w * w * (3 - 2 * w)
        return CHEST, arm, w
    if q.y > 1.13:
        return SPINE, CHEST, min(max((q.y - 1.13) / 0.16, 0.0), 1.0)
    return HIPS, SPINE, min(max((q.y - 0.94) / 0.15, 0.0), 1.0)


def finish(obj, part, kind, light=1.0):
    """Writes UV and UV2 for the shader."""
    mesh = obj.data
    info = []
    for v in mesh.vertices:
        a, b, w = bones_of(v.co, kind)
        fold = 0.5 + 0.5 * noise.noise(Vector((v.co.x * 11, v.co.y * 14, v.co.z * 11)))
        # Darker where the arms and legs hide the light.
        hidden = 0.0
        if kind in ("top", "arm") and abs(v.co.x) < 0.2 and v.co.y < 1.35:
            hidden = 0.25 * min(max((abs(v.co.x) - 0.11) / 0.06, 0.0), 1.0)
        if kind == "legs" and v.co.y < 0.86:
            hidden = 0.3 * min(max(1 - abs(v.co.x) / 0.06, 0.0), 1.0)
        info.append((a, b, w, light * (0.82 + 0.18 * fold) * (1 - hidden)))
    uv = mesh.uv_layers.new(name="UVMap")
    uv2 = mesh.uv_layers.new(name="UV2")
    for loop in mesh.loops:
        a, b, w, shade = info[loop.vertex_index]
        # glTF turns the second number round, so store 1 - it.
        uv.data[loop.index].uv = ((part + 0.5) / 8.0, 1 - shade)
        uv2.data[loop.index].uv = ((a * 16 + b + 0.5) / 256.0, 1 - w)
    for face in mesh.polygons:
        face.use_smooth = True
    return obj


def head(woman, wide):
    bm = bmesh.new()
    s = 0.95 if woman else 1.0
    blob(bm, (0, 1.645, -0.012), (0.074 * s, 0.093, 0.092 * s))      # skull
    blob(bm, (0, 1.6, 0.028), (0.058 * s, 0.062, 0.058 * s))         # face
    blob(bm, (0, 1.553, 0.045), (0.036 * s * wide, 0.027, 0.034))     # chin
    blob(bm, (0.033, 1.565, 0.012), (0.026 * wide, 0.03, 0.04))
    blob(bm, (-0.033, 1.565, 0.012), (0.026 * wide, 0.03, 0.04))
    blob(bm, (0, 1.605, 0.09), (0.011, 0.02, 0.014))                 # nose
    blob(bm, (0, 1.592, 0.093), (0.015, 0.01, 0.013))
    blob(bm, (0, 1.638, 0.071), (0.052, 0.009, 0.013))               # brow
    blob(bm, (0, 1.572, 0.078), (0.02, 0.009, 0.01))                 # lips
    for x in (1, -1):
        blob(bm, (0.075 * s * x, 1.612, -0.01), (0.009, 0.029, 0.017)) # ear
        blob(bm, (0.036 * x, 1.6, 0.056), (0.02, 0.018, 0.018))      # cheek
    r = 0.047 if woman else 0.058
    limb(bm, (0, 1.44, -0.02), (0, 1.56, -0.008), r + 0.006, r)
    return bm


def hair(style):
    bm = bmesh.new()
    if style == "cap":
        blob(bm, (0, 1.672, -0.012), (0.083, 0.078, 0.1))
        blob(bm, (0, 1.672, 0.112), (0.066, 0.009, 0.062))
    elif style == "beanie":
        blob(bm, (0, 1.69, -0.018), (0.084, 0.088, 0.1))
        blob(bm, (0, 1.65, -0.022), (0.087, 0.022, 0.101))
    else:
        blob(bm, (0, 1.675, -0.026), (0.08, 0.078, 0.095))
        blob(bm, (0, 1.63, -0.05), (0.079, 0.075, 0.066))
        blob(bm, (0.012, 1.722, 0.03), (0.055, 0.022, 0.048))
    if style == "long":
        for x in (1, -1):
            limb(bm, (0.062 * x, 1.66, -0.02), (0.075 * x, 1.45, -0.035), 0.03, 0.026, 1.5)
        limb(bm, (0, 1.64, -0.08), (0, 1.36, -0.105), 0.07, 0.055, 0.6)
    if style == "tail":
        blob(bm, (0, 1.69, -0.118), (0.026, 0.026, 0.026))
        limb(bm, (0, 1.685, -0.13), (0, 1.47, -0.135), 0.03, 0.014)
    return bm


def top(woman, girth, sleeve, coat, hood):
    """sleeve: 1 = to the wrist, 0.45 = a T-shirt."""
    j = JOINTS
    bm = bmesh.new()
    g = girth
    bottom = 0.8 if coat else 0.9
    if woman:
        limb(bm, (0, bottom, 0), (0, 1.0, -0.005), 0.135 * g, 0.125 * g, 0.8)
        blob(bm, (0, 1.1, 0), (0.118 * g, 0.12, 0.09 * g))
        blob(bm, (0, 1.27, -0.012), (0.138 * g, 0.15, 0.095 * g))
        for x in (1, -1):
            blob(bm, (0.062 * x, 1.265, 0.062), (0.062, 0.062, 0.052))
    else:
        limb(bm, (0, bottom, 0), (0, 1.0, 0), 0.135 * g, 0.138 * g, 0.78)
        blob(bm, (0, 1.1, 0.008), (0.142 * g, 0.14, 0.108 * g))
        blob(bm, (0, 1.29, -0.01), (0.162 * g, 0.155, 0.108 * g))
    # Over the hips, wider than the trousers.
    for y in (bottom, bottom + 0.06, bottom + 0.12):
        blob(bm, (0, y, -0.008), (0.176 * g - 0.01 * woman, 0.075, 0.122 * g))
    blob(bm, (0, 1.4, -0.022), (0.145 if woman else 0.162, 0.045, 0.066))
    limb(bm, (0, 1.4, -0.02), (0, 1.462, -0.018), 0.082, 0.066)      # collar
    if hood:
        blob(bm, (0, 1.44, -0.085), (0.095, 0.05, 0.055))
    ra = (0.05 if woman else 0.058) * (1.12 if coat else 1.0) * (0.5 + 0.5 * g)
    for m in (lambda p: p, mirror):
        a, b, c = m(j["shoulder"]), m(j["elbow"]), m(j["wrist"])
        limb(bm, a + m(Vector((-0.012, -0.012, 0))), a.lerp(b, min(1.0, sleeve / 0.55)), ra, ra * 0.88)
        if sleeve > 0.55:
            limb(bm, b, b.lerp(c, (sleeve - 0.55) / 0.45), ra * 0.88, ra * 0.7)
    return bm


def legs(woman, girth, short):
    j = JOINTS
    bm = bmesh.new()
    g = girth
    blob(bm, (0, 0.95, -0.008), (0.142 * g * (1.05 if woman else 1), 0.085, 0.102 * g))
    for m in (lambda p: p, mirror):
        a, b, c = m(j["hip"]), m(j["knee"]), m(j["ankle"])
        blob(bm, a + Vector((0, -0.02, -0.03)), (0.082 * g, 0.09, 0.085 * g))
        limb(bm, a, b, 0.083 * g, 0.061)
        if short:
            continue
        limb(bm, b, b.lerp(c, 0.3) + Vector((0, 0, -0.008)), 0.06, 0.058)
        limb(bm, b.lerp(c, 0.3) + Vector((0, 0, -0.008)), c + Vector((0, 0.0, 0)), 0.058, 0.048 if woman else 0.052)
    return bm


def bare_arm(m):
    j = JOINTS
    bm = bmesh.new()
    a, b, c = m(j["shoulder"]), m(j["elbow"]), m(j["wrist"])
    limb(bm, a.lerp(b, 0.6), b, 0.041, 0.036)
    limb(bm, b, c, 0.037, 0.025)
    return bm


def bare_shin(m):
    j = JOINTS
    bm = bmesh.new()
    b, c = m(j["knee"]), m(j["ankle"])
    limb(bm, b + Vector((0, 0.09, 0)), b, 0.056, 0.05)
    limb(bm, b, b.lerp(c, 0.35) + Vector((0, 0, -0.012)), 0.05, 0.05)
    limb(bm, b.lerp(c, 0.35) + Vector((0, 0, -0.012)), c, 0.05, 0.034)
    return bm


def hand(m):
    j = JOINTS
    bm = bmesh.new()
    c = m(j["wrist"])
    side = 1 if c.x > 0 else -1
    limb(bm, c + Vector((0, 0.02, 0)), c + Vector((0.002 * side, -0.03, 0.004)), 0.024, 0.027, 1.2)
    blob(bm, c + Vector((0.004 * side, -0.06, 0.012)), (0.017, 0.042, 0.037))
    for i in range(4):
        z = 0.038 - i * 0.018
        limb(bm, c + Vector((0.004 * side, -0.09, z)), c + Vector((-0.012 * side, -0.165 + abs(i - 1.3) * 0.009, z + 0.004)), 0.0095, 0.008)
    limb(bm, c + Vector((0, -0.04, 0.035)), c + Vector((-0.012 * side, -0.095, 0.062)), 0.012, 0.009)
    return bm


def shoe(m):
    c = m(JOINTS["ankle"])
    bm = bmesh.new()
    blob(bm, c + Vector((0, -0.035, -0.012)), (0.041, 0.05, 0.055))
    limb(bm, c + Vector((0, -0.058, 0.0)), c + Vector((0, -0.062, 0.135)), 0.043, 0.036, 1.0)
    # Flat on the ground.
    for v in bm.verts:
        v.co.y = max(v.co.y, 0.002)
    return bm


PEOPLE = {
    # woman, girth, sleeve, coat, hood, hair, short trousers, jaw
    "Man": (False, 1.0, 1.0, False, True, "short", False, 1.05),
    "Fan": (False, 1.12, 0.42, False, False, "cap", True, 1.12),
    "Woman": (True, 1.0, 1.0, True, False, "long", False, 0.9),
    "Girl": (True, 0.94, 0.42, False, False, "tail", False, 0.88),
    "Elder": (False, 1.2, 1.0, True, False, "beanie", False, 1.08),
}


def build(name, options):
    woman, girth, sleeve, coat, hood, style, short, jaw = options
    seed = float(sum(map(ord, name)))
    voxel = 0.0085
    parts = []

    def add(bm, kind, part, size, smooth=6, folds=0.0, light=1.0, fine=None, hem=None):
        parts.append((melt(bm, fine or voxel, smooth, folds, seed, hem), part, kind, light, FACES[size]))

    add(head(woman, jaw), "head", SKIN, "head", 3, fine=0.006)
    is_hat = style in ("cap", "beanie")
    add(hair(style), "hair", EXTRA if is_hat else HAIR, "hair", 4, 0.0 if is_hat else 0.004)
    add(top(woman, girth, sleeve, coat, hood), "top", TOP, "top", 8, 0.007 if sleeve == 1.0 else 0.005, hem=0.78 if coat else 0.875)
    add(legs(woman, girth, short), "legs", LEGS, "legs", 6, 0.006)
    for m in (lambda p: Vector(p), mirror):
        add(hand(m), "hand", SKIN, "hand", 2, fine=0.006)
        add(shoe(m), "shoe", SHOES, "shoe", 3)
        if sleeve < 1.0:
            add(bare_arm(m), "arm", SKIN, "arm", 4)
        if short:
            add(bare_shin(m), "legs", SKIN, "arm", 4)
    for level, keep in enumerate(LEVELS):
        copies = [finish(simpler(obj, max(10, int(faces * keep))), part, kind, light)
                  for obj, part, kind, light, faces in parts]
        bpy.ops.object.select_all(action="DESELECT")
        for obj in copies:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = copies[0]
        bpy.ops.object.join()
        copies[0].data.transform(TO_BLENDER)
        copies[0].name = copies[0].data.name = "%s_%d" % (name, level)
        print("P", copies[0].name, sum(len(f.vertices) - 2 for f in copies[0].data.polygons))
    for obj, *_ in parts:
        bpy.data.objects.remove(obj)


bpy.ops.wm.read_factory_settings(use_empty=True)
for person, choices in PEOPLE.items():
    build(person, choices)
os.makedirs(os.path.join(ROOT, "assets/people"), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets/people/people.glb"), export_yup=True,
                          export_apply=True, export_materials="NONE")
