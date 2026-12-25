"""Builds the driver you see from the driver's seat: two arms with gloves that hold the
steering wheel, and the body and legs. Run it from the project folder with:

    blender -b --python tools/build_driver.py

It writes assets/driver/driver.glb. An arm is built around the point where the hand holds
the wheel: X = away from the middle of the wheel, Y = up along the rim, Z = to the driver.
The body is built around the driver's eyes: X = left, Y = up, Z = forwards. In metres.
Driver (scripts/driver.gd) uses WRIST, FOREARM and UPPER_ARM too: change them together.
"""
import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector, noise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WRIST = Vector((0.044, -0.004, 0.1))
FOREARM = 0.27
UPPER_ARM = 0.31
# Name: colour, roughness
MATERIALS = {
    "driver_suit": ((0.15, 0.16, 0.18), 0.9),
    "driver_glove": ((0.05, 0.05, 0.055), 0.75),
    "driver_rubber": ((0.13, 0.135, 0.145), 0.55),
    "driver_accent": ((0.5, 0.02, 0.02), 0.75),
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


def loft(rings, name, mat):
    """A tube through rings of points. Pairs next to each other are joined."""
    bm = bmesh.new()
    grid = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for a, b in zip(grid, grid[1:]):
        for j in range(n):
            bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    return apply(link(mesh, name, mat))


def cord(points, radius, mat):
    """A seam."""
    curve = bpy.data.curves.new("cord", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = radius
    curve.bevel_resolution = 1
    curve.resolution_u = 4
    line = curve.splines.new("BEZIER")
    line.bezier_points.add(len(points) - 1)
    for p, co in zip(line.bezier_points, points):
        p.co = co
        p.handle_left_type = p.handle_right_type = "AUTO"
    return apply(link(curve, "cord", mat))


def pad(c, size, rot, mat):
    bm = bmesh.new()
    place = Matrix.Translation(c) @ Matrix.Rotation(math.radians(rot), 4, "Y") @ Matrix.Diagonal((*size, 1))
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=0.5, matrix=place)
    mesh = bpy.data.meshes.new("pad")
    bm.to_mesh(mesh)
    bm.free()
    return apply(link(mesh, "pad", mat))


# Each finger: its height on the rim, how long and how thick it is.
FINGERS = ((0.034, 0.97, 0.0101), (0.0115, 1.05, 0.0104), (-0.011, 0.99, 0.01), (-0.032, 0.84, 0.0089))


def finger_line(y, long):
    """Knuckle, two joints and the tip of a finger that holds the rim, which runs along Y."""
    points = []
    for turn, away, spread in ((0, 0.038, 0.98), (78, 0.033, 1.08), (143, 0.031, 1.08), (203, 0.0275, 1.04)):
        t = math.radians(18 - turn * long)
        points.append(Vector((away * math.cos(t), y * spread, away * math.sin(t))))
    return points


def build_hand():
    limbs = []
    for y, long, r in FINGERS:
        line = finger_line(y, long)
        limbs += [(line[0], line[1], r * 1.12, r), (line[1], line[2], r * 1.03, r * 0.96),
                  (line[2], line[3], r * 0.96, r * 0.86)]
        # The bones in the back of the hand.
        limbs.append((WRIST + Vector((0.0, y * 0.45, -0.012)), line[0], 0.0165, 0.0128))
    thumb = [Vector((0.03, 0.022, 0.074)), Vector((0.014, 0.045, 0.045)), Vector((0.002, 0.066, 0.0315)),
             Vector((-0.009, 0.089, 0.0262))]
    limbs += [(WRIST + Vector((-0.006, 0.006, -0.012)), thumb[0], 0.02, 0.0185), (thumb[0], thumb[1], 0.0185, 0.0142),
              (thumb[1], thumb[2], 0.0138, 0.012), (thumb[2], thumb[3], 0.0121, 0.0104)]
    # The soft part of the palm, and the wrist.
    limbs += [(Vector((0.034, -0.02, 0.07)), Vector((0.035, -0.024, 0.03)), 0.017, 0.014),
              (WRIST + Vector((0, 0, 0.03)), WRIST + Vector((0, 0, -0.015)), 0.027, 0.0245)]
    made = [melt(limbs, "hand", "driver_glove", 0.0016, 5, 9000)]
    # Seams on the back of the fingers, and guards on the knuckles.
    for y, long, r in FINGERS:
        line = finger_line(y, long)
        far = r * 1.06
        made.append(cord([line[0] + Vector((far * 1.05, 0, 0.018)), line[0] + Vector((far * 1.15, 0, -0.004)),
                          line[1] + Vector((far * 0.95, 0, -0.001)), line[1] + Vector((far * 0.35, 0, -far * 0.98)),
                          line[2] + Vector((0.002, 0, -far * 1.02))], 0.0008, "driver_accent"))
        made.append(pad(line[0] + Vector((r * 0.98, 0, -0.002)), (0.009, 0.0175, 0.021), 10, "driver_rubber"))
        middle = line[0].lerp(line[1], 0.62)
        made.append(pad(middle + Vector((r * 0.86, 0, -0.001)), (0.007, 0.0135, 0.015), 15, "driver_rubber"))
    made.append(pad(thumb[1].lerp(thumb[2], 0.75) + Vector((0.003, 0.002, 0.0105)), (0.012, 0.018, 0.006), 0, "driver_rubber"))
    return made


def ring(z, rx, ry, folds, n=36, seed=0.0):
    """One ring of a sleeve around the arm, with folds in the cloth."""
    points = []
    for j in range(n):
        t = math.tau * j / n
        way = Vector((math.cos(t), math.sin(t), 0))
        crease = noise.noise(Vector((way.x * 1.3 + seed, way.y * 1.3, z * 34 + way.x * 1.1)))
        soft = noise.noise(Vector((way.x * 2.0, way.y * 2.0 + seed, z * 13)))
        grow = 1 + folds * (abs(crease) * 1.5 - 0.35 + soft * 0.5)
        points.append(WRIST + Vector((way.x * rx * grow, way.y * ry * grow, z)))
    return points


def blend(points, z):
    """A smooth curve through (z, value) points."""
    for (z0, a), (z1, b) in zip(points, points[1:]):
        if z <= z1:
            t = max(0.0, (z - z0) / (z1 - z0))
            t = t * t * (3 - 2 * t)
            return a + (b - a) * t
    return points[-1][1]


def build_sleeve():
    whole = FOREARM + UPPER_ARM
    thick = [(0.02, 0.031), (0.07, 0.037), (0.15, 0.047), (0.22, 0.05), (FOREARM, 0.049), (0.36, 0.055), (0.46, 0.063),
             (whole, 0.075)]
    folds = [(0.02, 0.05), (0.09, 0.1), (0.17, 0.09), (0.24, 0.17), (0.33, 0.16), (0.42, 0.09), (whole, 0.06)]
    zs = [0.025 + (whole - 0.025) * i / 84 for i in range(85)]
    sleeve = loft([ring(z, blend(thick, z), blend(thick, z) * 0.95, blend(folds, z)) for z in zs], "sleeve", "driver_suit")
    # A coloured stripe along the outside, a little above the cloth.
    stripes = []
    bm = bmesh.new()
    rows = []
    for z in zs[6:]:
        r = ring(z, blend(thick, z), blend(thick, z) * 0.95, blend(folds, z))
        middle = WRIST + Vector((0, 0, z))
        rows.append([bm.verts.new(middle + (r[j % 36] - middle) * 1.012) for j in (4, 5, 6, 7)])
    for a, b in zip(rows, rows[1:]):
        for j in range(3):
            bm.faces.new((a[j], a[j + 1], b[j + 1], b[j]))
    mesh = bpy.data.meshes.new("stripe")
    bm.to_mesh(mesh)
    bm.free()
    stripes.append(apply(link(mesh, "stripe", "driver_accent")))
    # The cuff of the glove, over the sleeve, with a strap.
    cuff_size = [(-0.018, 0.0275), (0.0, 0.0315), (0.02, 0.0375), (0.06, 0.0435), (0.075, 0.0455)]
    cuff_zs = [-0.018 + 0.093 * i / 16 for i in range(17)]
    cuff = [ring(z, blend(cuff_size, z), blend(cuff_size, z) * 0.93, 0.035, seed=5.0) for z in cuff_zs]
    inside = [ring(z, blend(cuff_size, z) - 0.003, blend(cuff_size, z) * 0.93 - 0.003, 0.03, seed=5.0) for z in (0.075, 0.045)]
    glove = loft(cuff + inside, "cuff", "driver_glove")
    edge = ring(0.0745, 0.0459, 0.0428, 0.035, seed=5.0)
    band = [ring(z, blend(cuff_size, z) + g, blend(cuff_size, z) * 0.93 + g, 0.03, seed=5.0)
            for z, g in ((-0.002, 0.0), (0.0, 0.0015), (0.009, 0.0015), (0.011, 0.0))]
    return [sleeve, glove, cord(edge + edge[:1], 0.0016, "driver_accent"), loft(band, "strap", "driver_rubber")] + stripes


def smooth_step(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = joined.data.name = name
    return joined


def build_arm(side):
    """side is 1 for the right arm, and -1 for the left one, which is its mirror image."""
    letter = "R" if side > 0 else "L"
    arm = join(build_hand() + build_sleeve(), "Arm" + letter)
    names = ("Hand" + letter, "Lower" + letter, "Upper" + letter)
    groups = [arm.vertex_groups.new(name=n) for n in names]
    for v in arm.data.vertices:
        z = v.co.z - WRIST.z
        lower = smooth_step(-0.02, 0.035, z)
        upper = smooth_step(FOREARM - 0.07, FOREARM + 0.07, z)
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
    limbs += [((0.09, -0.27, -0.09), (-0.09, -0.27, -0.09), 0.12, 0.12), ((0.07, -0.45, -0.07), (-0.07, -0.45, -0.07), 0.115, 0.115),
              ((0, -0.27, -0.09), (0, -0.6, -0.05), 0.125, 0.13), ((0.085, -0.62, -0.03), (-0.085, -0.62, -0.03), 0.125, 0.125)]
    shoes = []
    for s in (-1, 1):
        hip, knee, ankle = (s * 0.1, -0.61, 0.0), (s * 0.165, -0.47, 0.44), (s * 0.12, -0.79, 0.78)
        limbs += [((s * 0.12, -0.24, -0.09), (s * 0.2, -0.24, -0.08), 0.085, 0.075), (hip, knee, 0.098, 0.066),
                  (knee, ankle, 0.066, 0.045)]
        shoes += [(ankle, (s * 0.12, -0.83, 0.79), 0.044, 0.04), ((s * 0.12, -0.84, 0.77), (s * 0.12, -0.76, 0.93), 0.036, 0.034)]
    suit = melt(limbs, "suit", "driver_suit", 0.007, 6, 9000)
    for v in suit.data.vertices:
        p = v.co
        crease = abs(noise.noise(Vector((p.x * 9, p.y * 16, p.z * 15)))) * 1.4 + noise.noise(p * 24) * 0.4 - 0.4
        v.co = p + v.normal * crease * 0.011
    apply(suit)
    body = join([suit, melt(shoes, "shoes", "driver_shoe", 0.006, 5, 1600)], "Body")
    body.data.transform(TO_BLENDER)


bpy.ops.wm.read_factory_settings(use_empty=True)
build_arm(1)
build_arm(-1)
build_body()
bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "assets/driver/driver.glb"), export_format="GLB",
                          export_texcoords=False, export_animations=False)
print("Built driver", sum(len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"), "faces")
