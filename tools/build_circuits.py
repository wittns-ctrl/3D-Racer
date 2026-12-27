"""Makes four of the big tracks from downloaded models of whole circuits: Yas Marina, Fuji, the
Circuit of the Americas and Monza. Needs Python with numpy and Pillow.

    python3 -I tools/build_circuits.py monza <folder with scene.gltf>

The names are yas_marina, fuji, cota and monza. It finds the middle of the road (trace_circuits.py),
gives the parts and materials the names the game looks for, leaves out what nobody sees, and gives
trees, water and grass that look better. It writes assets/tracks/<name>/ and the route in
resources/tracks/. Afterwards run tools/build_barriers.py, import, and run tools/place_people.gd.
"""
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageFilter

from build_tracks import (Model, ROOT, Source, add_start, clear_share, crossed, face_normals, fill_ground,
                          loose_parts, picture_boxes, write_route)
from trace_circuits import draw, trace

# Things a car can hit are this close to the route, and start lower than this above it.
SOLID_REACH, SOLID_HEIGHT = 32.0, 4.5
# Loose things smaller than this aren't worth drawing, near the road and far away from it.
TINY_NEAR, TINY_FAR = 0.25, 1.0
FAR = 40.0


def points(low_x, high_y, metres, text):
    """Rough points of the lap, read from a picture of the circuit."""
    pairs = [p.split(",") for p in text.split()]
    return [(low_x + float(x) * metres, high_y - float(y) * metres) for x, y in pairs]


class Near:
    """Looks up how far triangles are from the route, and how high above it."""
    CELL = 4.0

    def __init__(self, route):
        self.route = route
        self.low = route[:, :2].min(0) - 160.0
        size = np.ceil((route[:, :2].max(0) + 160.0 - self.low) / self.CELL).astype(int)
        x, y = np.meshgrid(*[(np.arange(n) + 0.5) * self.CELL for n in size], indexing="ij")
        spots = np.stack([x.ravel(), y.ravel()], -1) + self.low
        rough = route[::4]
        first = np.concatenate([((spots[i:i + 20000, None] - rough[None, :, :2]) ** 2).sum(-1).argmin(1)
                                for i in range(0, len(spots), 20000)]) * 4
        self.nearest = first.reshape(size)

    def at(self, tris):
        middle = tris.mean(1)
        cell = np.clip(((middle[:, :2] - self.low) / self.CELL).astype(int), 0, np.array(self.nearest.shape) - 1)
        first = self.nearest[tuple(cell.T)]
        far, best = np.full(len(tris), 1e9), first.copy()
        for step in range(-4, 5):
            i = (first + step) % len(self.route)
            d = np.hypot(*(middle[:, :2] - self.route[i, :2]).T)
            best = np.where(d < far, i, best)
            far = np.minimum(far, d)
        return far, tris[..., 2].min(1) - self.route[best, 2]


def thin_out(tris, uv, normals, near, rough):
    """Leaves out tiny things, and joins corners that are very close together."""
    if len(tris) < 1500:
        return tris, uv, normals
    part = loose_parts(tris)
    count = part.max() + 1
    low, high = np.full((count, 3), 1e9), np.full((count, 3), -1e9)
    np.minimum.at(low, part, tris.min(1))
    np.maximum.at(high, part, tris.max(1))
    size = np.linalg.norm(high - low, axis=1)[part]
    far, _ = near.at(tris)
    keep = size > np.where(far < FAR, TINY_NEAR, TINY_FAR)
    tris, uv, normals, far = tris[keep], uv[keep], normals[keep], far[keep]
    # Only in crowded models: a wall of two big triangles stays exactly as it is.
    grid = np.where(far < FAR, 0.06, np.where(far < 120.0, 0.2, 0.45))
    grid = np.maximum(grid, rough)[:, None, None]
    longest = np.linalg.norm(tris - np.roll(tris, 1, 1), axis=2).max(1)
    small = longest < 3.0
    snapped = np.where(small[:, None, None], np.round(tris / grid) * grid, tris)
    area = np.linalg.norm(np.cross(snapped[:, 1] - snapped[:, 0], snapped[:, 2] - snapped[:, 0]), axis=1)
    keep = area > 1e-5
    snapped, uv, normals = snapped[keep], uv[keep], normals[keep]
    order = np.sort((snapped * 100).round().astype(np.int64) @ np.array([1, 1000003, 998244353]), axis=1)
    _, first = np.unique(order, axis=0, return_index=True)
    first.sort()
    return snapped[first], uv[first], normals[first]


def free_the_road(tris, uv, normals, near, room):
    """Leaves out boards and cones that stand on the road itself. Bridges stay."""
    # Long triangles need more than their middle.
    far, high = np.full(len(tris), 1e9), np.full(len(tris), 1e9)
    for a, b, c in ((1 / 3, 1 / 3, 1 / 3), (1, 0, 0), (0, 1, 0), (0, 0, 1), (0.5, 0.5, 0), (0, 0.5, 0.5), (0.5, 0, 0.5)):
        spot = tris[:, :1] * a + tris[:, 1:2] * b + tris[:, 2:] * c
        d, h = near.at(np.repeat(spot, 3, 1))
        high = np.where(d < far, h, high)
        far = np.minimum(far, d)
    inside = (far < room) & (high < 2.0) & (high > -1.0)
    if not inside.any():
        return tris, uv, normals
    part = loose_parts(tris)
    gone = np.zeros(part.max() + 1, bool)
    gone[part[inside]] = True
    keep = ~gone[part]
    return tris[keep], uv[keep], normals[keep]


def find_heights(tris, spots):
    """The highest ground within a metre of the height of each spot."""
    out = []
    for q in spots.reshape(-1, 3):
        t = tris[((tris[..., :2].min(1) <= q[:2]) & (tris[..., :2].max(1) >= q[:2])).all(1)]
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        side = lambda i, j: (t[:, j, 0] - t[:, i, 0]) * (q[1] - t[:, i, 1]) - (t[:, j, 1] - t[:, i, 1]) * (q[0] - t[:, i, 0])
        around = np.stack([side(0, 1), side(1, 2), side(2, 0)])
        inside = ((around >= 0).all(0) | (around <= 0).all(0)) & (np.abs(n[:, 2]) > 1e-9)
        t, n = t[inside], n[inside]
        z = t[:, 0, 2] - ((q[:2] - t[:, 0, :2]) * n[:, :2]).sum(1) / n[:, 2]
        z = z[np.abs(z - q[2]) < 1.0]
        out.append(z.max() if len(z) else q[2])
    return np.array(out).reshape(spots.shape[:-1])


def fill_holes(m, ground, route, holes, size=2.0):
    """A dark patch of asphalt over each hole, just below the road around it."""
    m.material("ROAD_PATCH", color=(0.16, 0.16, 0.16), rough=0.9)
    for along, across in holes:
        i = int(along / 2.0)
        ahead = (route[i + 1] - route[i]) / np.linalg.norm(route[i + 1] - route[i])
        right = np.array([ahead[1], -ahead[0], 0.0])
        middle = route[i] + ahead * (along - i * 2.0) + right * across
        a, b, c, d = [middle + ahead * x * size / 2 + right * y * size / 2 for x, y in ((-1, -1), (-1, 1), (1, 1), (1, -1))]
        t = np.array([(a, b, c), (a, c, d)])
        t[..., 2] = find_heights(ground, t) - 0.012
        m.add("Road", "ROAD_PATCH", t, t[..., :2] / 4.0)


def add_trees(m, spots, tall, seed):
    """The trees of the home circuit at these places. tall is their height in metres."""
    r = np.random.default_rng(seed)
    kinds = r.choice(3, len(spots), p=(0.55, 0.25, 0.2))
    for number, kind in enumerate(("linden", "birch", "spruce")):
        picture = Image.open(f"{ROOT}/assets/scenery/textures/{kind}_far.png")
        m.material("trees_home_" + kind, picture, "MASK")
        boxes = np.array(picture_boxes(picture, 0, 100000), float)
        mine = kinds == number
        pick = boxes[r.integers(0, len(boxes), mine.sum())] / [*picture.size, *picture.size]
        wide = tall[mine] * (pick[:, 2] - pick[:, 0]) * picture.width / ((pick[:, 3] - pick[:, 1]) * picture.height)
        t, uv = crossed(spots[mine], tall[mine], wide, pick, r.uniform(0, 3, mine.sum()))
        m.add("Decor", "trees_home_" + kind, t, uv)


def find_trees(tris):
    """The foot and the height of every loose tree."""
    part = loose_parts(tris)
    count = part.max() + 1
    low, high = np.full((count, 3), 1e9), np.full((count, 3), -1e9)
    np.minimum.at(low, part, tris.min(1))
    np.maximum.at(high, part, tris.max(1))
    middle = (low + high) / 2
    spots, tall = np.c_[middle[:, :2], low[:, 2] - 0.3], high[:, 2] - low[:, 2]
    # A tree is often two loose pictures, so keep one of those that share a place.
    order = np.argsort(-tall)
    kept = []
    for i in order:
        if tall[i] > 1.5 and all(np.hypot(*(spots[i, :2] - spots[j, :2])) > 1.5 for j in kept):
            kept.append(i)
    return spots[kept], tall[kept]


def add_water(m, tris, level, margin=700.0, step=40.0):
    """The sea all round, except where the ground covers it."""
    low, high = tris[..., :2].min((0, 1)) - margin, tris[..., :2].max((0, 1)) + margin
    size = np.ceil((high - low) / step).astype(int)
    filled = np.zeros(size, int)
    # Eight by eight spots in every square. Only squares with ground at all of them are left out.
    fine = draw(tris[..., :2] / (step / 8), low / (step / 8), size * 8)
    for i in range(8):
        for j in range(8):
            filled += fine[j::8, i::8].T[:size[0], :size[1]]
    x, y = np.where(filled < 64)
    a = np.c_[low[0] + x * step, low[1] + y * step]
    corner = lambda dx, dy: np.c_[a + [dx * step, dy * step], np.full(len(a), level)]
    p, q, r, s = corner(0, 0), corner(1, 0), corner(1, 1), corner(0, 1)
    t = np.concatenate([np.stack([p, q, r], 1), np.stack([p, r, s], 1)])
    m.material("WATER", color=(0.05, 0.12, 0.16), rough=0.1)
    m.add("Decor", "WATER", t, t[..., :2] / 10.0)


class Plan:
    """What the materials of one download are. Every list has the start of their names."""

    def __init__(self, **values):
        self.scale, self.lap, self.road, self.beside = 1.0, [], [], []
        # New name -> the old names. The first word says how it feels, and how it looks.
        self.names = {}
        self.drop, self.trees, self.decals = [], [], []
        # Better pictures and plain colours for the new names. same is for old ones.
        self.pictures, self.colors, self.same = {}, {}, {}
        # Pictures that repeat every few metres of ground, instead of the model's own way.
        self.repeat = {}
        self.line, self.line_half, self.around = 150.0, 7.0, GRASS
        # Separators between the road and the pit lane, which the route may not cross.
        self.walls = []
        # Things that stand closer to the middle of the road than this are taken away.
        self.clear = 5.0
        # Heavy things far from the road: joins corners that are this close together, in metres.
        self.rough = {}
        # Materials that hold pieces of the road between other things.
        self.mixed = []
        # Holes in the road of the model: metres along the lap, and to the right of the middle.
        self.holes = []
        self.water = None
        self.__dict__.update(values)


# From the highway and Motegi.
GRASS = "assets/tracks/highway/textures/GRASS_BANK.jpg"
GRAVEL = "assets/tracks/motegi/textures/GRVL_MOTEGI.jpg"
FLOORS = {"ROAD": "Road", "PAVE": "Road", "KERB": "Road", "GRAVEL": "Road", "GRASS": "Ground", "DIRT": "Ground"}


def build(name, plan, folder):
    s = Source(folder, plan.scale)
    join = lambda names: np.concatenate([s.parts[n][0] for n in names])
    route, _ = trace(join(plan.road), join(plan.beside) if plan.beside else np.zeros((0, 3, 3)),
                     np.array(plan.lap) * plan.scale, join(plan.walls) if plan.walls else None)
    write_route(name, route)
    print(f"   the lap is {len(route) * 2} m")
    near = Near(route)
    m = Model(name)
    new_names = {old: new for new, olds in plan.names.items() for old in olds}
    unknown = [old for old in (*new_names, *plan.drop, *plan.trees, *plan.decals) if old not in s.parts]
    if unknown:
        print("   not in this model:", unknown)
    ground = []
    for old, (t, n, uv) in s.parts.items():
        if old in plan.drop or old in plan.trees:
            continue
        new = new_names.get(old, "THING_" + old.replace("tentrail", "Y").replace("logoansa", "M").replace("Fuji_Mat_2.021", "F"))
        picture = plan.pictures.get(new, s.picture(plan.same.get(old, old)))
        if isinstance(picture, str):
            picture = Image.open(f"{ROOT}/{picture}")
        color = plan.colors.get(new)
        if color is not None:
            picture = None
        elif picture is None:
            color = next(x for x in s.g["materials"] if x["name"] == old)["pbrMetallicRoughness"].get("baseColorFactor", [0.8] * 3)[:3]
        kind = FLOORS.get(new.split("_")[0])
        mode = "BLEND" if old in plan.decals else "MASK" if kind is None and clear_share(picture) > 0.03 else "OPAQUE"
        if picture is not None and max(picture.size) < 256:
            # The tiny pictures of old games: bigger ones look softer.
            if kind == "Road":
                picture = picture.convert("RGB").filter(ImageFilter.MedianFilter(5))
            picture = picture.convert("RGBA").resize([v * 4 for v in picture.size], Image.LANCZOS)
        m.material(new, picture, mode, color, limit=2048 if kind else 1024)
        if old in plan.decals:
            m.add("Decal", new, t + [0, 0, 0.012], uv, n)
            continue
        if old in plan.mixed:
            far, high = near.at(t)
            floor = (np.abs(face_normals(t)[:, 2]) > 0.9) & (far < 14.0) & (np.abs(high) < 0.3)
            m.material("ROAD_MIXED", picture, "OPAQUE", color, limit=2048)
            m.add("Road", "ROAD_MIXED", t[floor], uv[floor], n[floor])
            ground.append(t[floor])
            t, uv, n = t[~floor], uv[~floor], n[~floor]
        if kind is None:
            t, uv, n = thin_out(t, uv, n, near, plan.rough.get(old, 0.0))
            t, uv, n = free_the_road(t, uv, n, near, plan.clear)
            far, high = near.at(t)
            solid = (far < SOLID_REACH) & (high < SOLID_HEIGHT)
            m.add("Solid", new, t[solid], uv[solid], n[solid])
            m.add("Decor", new, t[~solid], uv[~solid], n[~solid])
            continue
        if new in plan.repeat:
            uv = t[..., :2] / plan.repeat[new]
        # The sides of a floor stop a car, but nobody drives on them.
        flat = np.abs(face_normals(t)[:, 2]) > 0.5
        m.add(kind, new, t[flat], uv[flat], n[flat])
        m.add("Solid", new, t[~flat], uv[~flat], n[~flat])
        ground.append(t[flat])
    ground = np.concatenate(ground)
    if plan.holes:
        fill_holes(m, ground, route, plan.holes)
    if plan.trees:
        spots, tall = find_trees(join([x for x in plan.trees if x in s.parts]))
        print(f"   {len(spots)} trees")
        add_trees(m, spots, np.clip(tall, 4.0, 18.0), 5)
    if plan.water is not None:
        add_water(m, ground, plan.water)
    else:
        m.material("GRASS_AROUND", s.picture(plan.around) if plan.around in s.parts else Image.open(f"{ROOT}/{plan.around}"))
        fill_ground(m, "GRASS_AROUND", ground, 6.0, 10.0, 260.0, route)
    add_start(m, route, plan.line, plan.line_half, height=lambda spots: find_heights(ground, spots))
    m.save()
    write_import_settings(name)


def write_import_settings(name):
    """The same settings as Motegi, if this model has none yet."""
    folder = f"{ROOT}/assets/tracks"
    for path in [f"{folder}/{name}/{name}.gltf"] + [f"{folder}/{name}/textures/{x}" for x in os.listdir(f"{folder}/{name}/textures")]:
        if path.endswith(".import") or os.path.exists(path + ".import"):
            continue
        is_model = path.endswith(".gltf")
        text = open(f"{folder}/motegi/" + ("motegi.gltf.import" if is_model else "textures/ALPINEBR.jpg.import")).read()
        kind = 'importer="scene"\nimporter_version=1\ntype="PackedScene"' if is_model else 'importer="texture"\ntype="CompressedTexture2D"'
        text = f'[remap]\n\n{kind}\n\n[deps]\n\nsource_file="res://{os.path.relpath(path, ROOT)}"\n\n' + text[text.index("[params]"):]
        open(path + ".import", "w").write(text)


# --- The four circuits ------------------------------------------------------------------

def numbers(start, *values):
    return [f"{start}{v}" for v in values]


def yas_marina():
    y = lambda *v: numbers("tentrail_", *v)
    a = lambda text: points(-434.0, 257.0, 464 / 1500, text)
    b = lambda text: points(100.0, 257.0, 316 / 1500, text)
    c = lambda text: points(-434.0, 60.0, 349 / 1400, text)
    d = lambda text: points(-434.4, 256.9, 0.567, text)
    return Plan(
        scale=2.0, road=y(32), beside=y(29, 31, 30, 26),
        lap=a("925,320 1080,620") + d("631,420 700,548 735,565 800,528 880,470 917,425 910,345 928,290")
        + b("30,715 130,660 350,650 550,590 720,520 1000,385 1200,300 1310,245 1345,195 1300,150 1000,155 600,160 100,158")
        + d("800,60 600,62") + a("1000,117 700,115 645,120 645,160 668,215 560,285 420,405 345,540")
        + c("370,60 240,420 180,620 155,900 135,1170 160,1210 265,1212 295,1270 335,1292 450,1250 590,1195 575,1130 470,920 "
            "345,680 350,560 405,385 510,310 625,248 680,330 745,430 850,415 970,375 965,280 850,20")
        + a("650,570 600,480 640,410 780,275 850,238"),
        names={
            "ROAD_YAS": y(32), "PAVE_GREY": y(29), "PAVE_PADDOCK": y(19), "PAVE_BLUE": y(31), "PAVE_NAVY": y(27),
            "PAVE_LINES": y(28), "PAVE_DRAIN": y(30), "PAVE_GREEN": y(25), "PAVE_LOGO": y(68),
            "KERB_YAS_A": y(20), "KERB_YAS_B": y(21), "KERB_YAS_C": y(18), "GRAVEL_SAND": y(26), "GRASS_YAS": y(69),
            "TREE_PALM": y(70), "FENCE_MESH": y(73), "FENCE_WIRES": y(72), "FENCE_RAILS": y(75),
            "ROOF_SAILS": y(6), "ROOF_TILES": y(44), "SEAT_STEPS": y(61), "SEAT_BOARDS": y(7), "SEAT_WALLS": y(23),
            "SEAT_FRAMES": y(86), "SEAT_TERRACE": y(11),
        },
        # People drawn on boards (the game has its own), old tyre marks and tiny lamps.
        drop=y(0, 1, 24, 56, 64, 71, 76, 77, 78, 79, 80, 81, 83, 85, 87, 88, 90, 92, 93, 94, 96, 97),
        clear=6.5, line=250.0, line_half=8.4, water=-2.6,
        rough={"tentrail_57": 0.3, "tentrail_89": 0.2, "tentrail_86": 0.12, "tentrail_8": 0.12, "Merged_materials": 0.12})


def monza():
    z = lambda *v: numbers("logoansa_", *v)
    trees = {f"TREE_{v}": z(v) for v in (10, 20, 21, 22, 23, 25)}
    return Plan(
        scale=0.991, road=z(95, 79, 80, 81), beside=z(93, 82, 84),
        lap=points(-1346.1, 893.5, 1.706,
                   "1200,675 1000,677 700,682 585,685 555,690 540,678 500,676 478,690 440,692 370,690 300,670 210,590 170,450 "
                   "150,350 142,290 115,275 95,220 45,115 60,70 110,52 200,42 240,50 280,100 400,255 510,352 600,435 665,495 "
                   "715,490 745,505 770,524 1000,525 1350,532 1390,560 1385,600 1330,650 1270,668"),
        names=trees | {
            "ROAD_MONZA": z(95), "ROAD_GRID_A": z(79), "ROAD_GRID_B": z(80), "ROAD_GRID_C": z(81), "PAVE_APRON": z(84),
            "PAVE_ASPHALT": z(93), "PAVE_BANKING": z(86), "PAVE_CONCRETE": z(78), "KERB_WHITE": z(83), "KERB_RED": z(85),
            "GRAVEL_MONZA": z(82), "GRASS_MONZA": ["logoansa"], "FENCE_MESH": z(9), "SEAT_WIDE": z(46), "SEAT_NARROW": z(45),
        },
        decals=z(54), drop=z(0, 36, 37, 38, 39, 90, 91, 96, 97),
        # No cigarette adverts.
        same={"logoansa_62": "logoansa_66", "logoansa_74": "logoansa_66"},
        around="logoansa", walls=["Merged_materials"], mixed=["Merged_materials"], clear=4.0, line=450.0, line_half=13.6)


def cota():
    kinds = ["bush_b_type_a", "tree_pine_fine_a_type_a", "tree_lemans_a_01", "tree_lemans_b_01"]
    kinds += [f"tree_springgreen_a_type_{x}" for x in "abcd"] + [f"tree_oak_c_type_{x}" for x in "abcdef"]
    return Plan(
        scale=101.23, road=["road_common-road", "road_common-road_dark"],
        beside=["asphalt-", "asphalt-asphalt", "ripple-", "asphalt_painted-asphalt-red", "asphalt_painted-blue_royal",
                "asphalt_painted-white", "asphalt_painted-green_jade"],
        lap=points(-10.3, 6.3, 0.01433,
                   "110,500 200,570 400,715 520,803 535,795 500,700 497,640 540,595 640,535 680,480 740,430 760,370 800,340 "
                   "870,365 920,365 975,305 1010,297 1050,332 1180,305 1230,260 1300,165 1355,90 1330,82 1180,120 900,185 "
                   "700,220 545,242 540,255 590,330 620,375 600,390 550,380 530,345 490,310 460,305 465,335 510,400 525,440 "
                   "490,510 430,540 360,510 310,440 270,395 230,395 100,465 85,480"),
        names={
            "ROAD_COTA": ["road_common-road"], "ROAD_COTA_DARK": ["road_common-road_dark"], "PAVE_LOT": ["asphalt-"],
            "PAVE_PATCH": ["asphalt-asphalt"], "PAVE_RED": ["asphalt_painted-asphalt-red"],
            "PAVE_BLUE": ["asphalt_painted-blue_royal"], "PAVE_GREEN": ["asphalt_painted-green_jade"],
            "PAVE_WHITE": ["asphalt_painted-white"], "PAVE_BLACK": ["asphalt_painted-black"], "KERB_COTA": ["ripple-"],
            "GRAVEL_COTA": ["sand-"], "GRASS_COTA": ["grass-"], "GRASS_OUTER": ["grassoutter-"], "DIRT_COTA": ["dirt-"],
            "FENCE_WIRE": ["fencewire-"], "TREE_LINE": ["treeline-"], "SEAT_COTA": ["seats"], "SEAT_METAL": ["seats_metal"],
            "SEAT_CONCRETE": ["concrete_gen"], "SEAT_FLOOR": ["metal_base"], "SEAT_STEEL": ["metal_unique"], "SEAT_BENCHES": ["Material_0"],
            "ROOF_CANVAS": ["canvas_gen"], "ROOF_TENTS": ["mat_canvas_white_roof"], "ROOF_ROUND": ["medium_roof"],
            # These only had letters on them, where adverts should come.
            "SIGN_DARK": ["Material_2", "Material_6", "Material_10", "event_billboard_c-", "branding_banners_base_a",
                          "branding_billboard_d_base_a", "Material_4", "branding_television"],
            "SIGN_RED": ["Material_8", "Material_11", "event_billboard_c", "basicspec-mat_branding_banners_base_a",
                         "mat_branding_concrete_base_a"],
            "SIGN_NAVY": ["branding_banner_long_base_a", "event_banners-mat_branding_banners_base_a",
                          "basicspec-mat_branding_rounded_pit_overpass_base_a"],
        },
        colors={"SIGN_DARK": (0.03, 0.03, 0.035), "SIGN_RED": (0.32, 0.02, 0.02), "SIGN_NAVY": (0.015, 0.03, 0.12)},
        decals=["overlay-"], drop=["crowd-crowd_group", "cota_sky_hills", "moutains_range-cota_sky_hills", "material"],
        trees=["tree-org_" + x for x in kinds], around="grassoutter-", walls=["techpro_yo"], clear=5.5, line=330.0, line_half=12.0)


def fuji():
    f = lambda *v: numbers("Fuji_Mat_2.021_", *v)
    return Plan(
        scale=0.957, road=f(14), holes=[(201.0, 0.9)],
        lap=points(-966.4, 366.3, 1.3404,
                   "300,77 700,77 1100,77 1310,78 1345,95 1320,140 1280,175 1180,200 1000,240 965,255 940,330 900,410 825,455 "
                   "760,430 732,390 732,260 715,235 680,238 620,300 560,385 480,430 380,460 280,457 180,450 170,440 190,420 "
                   "192,398 165,378 145,360 115,270 125,240 160,232 220,240 265,210 275,165 250,148 190,155 130,140 95,110 "
                   "100,85 130,77"),
        names={
            "ROAD_FUJI": f(14), "PAVE_DARK": f(9), "PAVE_FUJI": f(10), "GRASS_FUJI": f(1), "GRAVEL_FUJI": f(19), "KERB_FUJI": f(13),
            "FENCE_CROSS": f(5), "FENCE_WIRE": f(6), "TREE_LINE": f(2), "SEAT_BLUE": f(8), "SEAT_RED": f(20),
            "CONCRETE_FUJI": f(3, 7, 26),
        },
        trees=f(11), pictures={"GRASS_FUJI": GRASS, "GRAVEL_FUJI": GRAVEL}, repeat={"GRASS_FUJI": 5.0, "GRAVEL_FUJI": 4.0},
        clear=7.0, line=650.0, line_half=10.0)


if __name__ == "__main__":
    build(sys.argv[1], {"yas_marina": yas_marina, "monza": monza, "cota": cota, "fuji": fuji}[sys.argv[1]](), sys.argv[2])
