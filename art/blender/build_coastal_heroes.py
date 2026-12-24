"""Rebuild all three landmarks with python3 art/blender/build_coastal_heroes.py.

Also runs directly in background Blender (factory startup). Delete the local
art/.heroes/ cache to regenerate from seeds. Use --generate to stop after
mesh optimization. Hunyuan supplies the sculpt only; Blender bakes both
texture maps after retopology, avoiding the high-res paint pass.
"""

import hashlib
import json
import shutil
import subprocess
import sys
from math import cos, pi, sin, tau
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / "art/.heroes"
BIN = Path.home() / ".smitharness/venv/bin"
BLENDER = "/Applications/Blender.app/Contents/MacOS/Blender"
HEROES = {
    "coastal_lighthouse": (
        14.0,
        4500,
        41,
        "Tall tapered circular weathered stone lighthouse with broad alternating vermilion red and chalk white horizontal stripes, dark iron gallery railing, golden glass lantern with domed patinated copper roof and finial, arched blue door, small windows.",
    ),
    "palm_tree_hero": (
        7.5,
        3500,
        73,
        "Single mature date palm tree with long gently curved leaning scaly tan bark trunk and elegant layered crown of arching feather-shaped green fronds, distinct separated leaves.",
    ),
    "coastal_villa": (
        8.0,
        4200,
        89,
        "Two storey terraced Mediterranean villa, warm cream limestone masonry, terracotta tiled hip roofs, deep arched balcony with three arches and columns, turquoise blue shutters, carved stone trim, side terrace.",
    ),
}


def generate(name):
    height, budget, seed, subject = HEROES[name]
    prompt = (
        subject
        + " Stylized low poly Mediterranean coastal game asset, sunlit three quarter view. Entire object centered isolated on plain white background, no scenery, no plinth, no text."
    )
    concept = CACHE / (name + ".png")
    raw = CACHE / (name + "_raw.glb")
    source = CACHE / (name + ".glb")

    def stage(out, *args):
        if not out.exists():
            pending = out.with_name(out.stem + "_pending" + out.suffix)
            subprocess.run([BIN / "smitharness-media", *args, "--out", pending], check=True)
            pending.replace(out)

    stage(concept, "concept-image", "--seed", str(seed), "--prompt", prompt)
    stage(raw, "mesh-gen", "--seed", str(seed), "--image", concept, "--no-texture")
    # The optimizer has a 2% minimum retention ratio. Use a coarse
    # intermediate for very dense foliage to stay under its validation cap.
    if name == "palm_tree_hero":
        coarse = CACHE / (name + "_coarse.glb")
        stage(
            coarse,
            "mesh-optimize",
            "--in",
            raw,
            "--target-tris",
            "25000",
            "--height-m",
            str(height),
            "--preview",
            CACHE / (name + "_coarse.png"),
        )
        raw = coarse
    stage(
        source,
        "mesh-optimize",
        "--in",
        raw,
        "--target-tris",
        str(budget),
        "--height-m",
        str(height),
        "--preview",
        CACHE / (name + "_shape.png"),
    )


if "bpy" in sys.modules:
    import bpy
    import numpy as np
    from mathutils import Vector


def sections(name):
    """Cut horizontal sections in the optimized sculpt before rebuilding clean loops."""
    bpy.ops.import_scene.gltf(filepath=str(CACHE / (name + ".glb")))
    obj = bpy.context.object
    verts = np.array([obj.matrix_world @ v.co for v in obj.data.vertices])
    edges = np.array([e.vertices[:] for e in obj.data.edges])
    a, b = verts[edges[:, 0]], verts[edges[:, 1]]
    bpy.data.objects.remove(obj, do_unlink=True)

    def cut(z):
        mask = (a[:, 2] < z) != (b[:, 2] < z)
        start = a[mask]
        delta = b[mask] - start
        return (start + delta * ((z - start[:, 2:]) / delta[:, 2:]))[:, :2]

    return cut


# Tile recipes: sRGB, roughness, metalness. Reuse the same UV layout for both maps.
PALETTE = {
    "chalk": ("fff4dd", 0.83, 0),
    "red": ("e13b24", 0.72, 0),
    "iron": ("233745", 0.41, 0.6),
    "brass": ("f2ad45", 0.34, 0.68),
    "copper": ("b55b31", 0.46, 0.62),
    "light": ("ffdc77", 0.21, 0.05),
    "blue": ("176681", 0.54, 0),
    "glass": ("163548", 0.24, 0.12),
    "stone": ("dfbd8b", 0.85, 0),
    "tile": ("d85e34", 0.65, 0),
    "ridge": ("ec7844", 0.7, 0),
    "shade": ("a57753", 0.85, 0),
    "shutter": ("168481", 0.52, 0),
    "trim": ("fff0c8", 0.79, 0),
    "bark": ("ad7044", 0.9, 0),
    "dates": ("e68a28", 0.52, 0),
    "sage": ("98bf42", 0.68, 0),
    "leaf": ("529839", 0.63, 0),
    "pine": ("20704a", 0.7, 0),
}


def bake(name, keys, seed):
    """Bake pigment, weathering, relief shadows and packed roughness/metallic."""
    rng = np.random.default_rng(seed)
    size = 128
    cols = 4
    rows = 2 if len(keys) <= 8 else 4
    h, w = rows * size, cols * size
    rgb = np.zeros((h, w, 4), dtype="f")
    orm = np.ones_like(rgb)
    y, x = (np.indices((size, size)) - 5) / (size - 11)
    for i, key in enumerate(keys):
        color, rough, metal = PALETTE[key]
        tint = np.array(list(bytes.fromhex(color))) / 255
        grain = rng.normal(size=x.shape)
        cloud = sum(
            np.sin(x * f + rng.random() * 6) * np.cos(y * f * 0.73 + rng.random() * 6)
            for f in (9, 17, 33, 58, 107)
        )
        tone = 1 + grain * 0.03 + cloud * 0.03
        if key in ("stone", "chalk", "red"):
            row = y * 9 + 0.012 * grain
            col = x * 5 + 0.5 * (np.floor(row) % 2) + 0.009 * grain
            joint = (row % 1 < 0.066) | (col % 1 < 0.045)
            tone += 0.045 * np.sin(17 * np.floor(col) + 5 * np.floor(row)) - 0.16 * joint
            tone -= 0.18 * np.clip((cloud + grain - 2.4), 0, 1)
            tone -= 0.17 * np.exp(-np.maximum(y, 0) * 14)
        elif key == "tile":
            course = (y * 9) % 1
            tone += 0.15 * np.cos(x * 24 * pi) - 0.29 * (course < 0.11) + 0.12 * course
        elif key in ("blue", "shutter"):
            lines = ((x if key == "blue" else y) * 12) % 1
            tone += 0.15 * lines - 0.27 * (lines < 0.15)
        elif key in ("light", "glass"):
            tone += 0.23 * y - 0.16 + 0.2 * ((x - y * 0.55) % 1 < 0.14)
        elif key == "copper":
            patina = np.clip((cloud + 0.5 * grain - 1.15) * 0.52, 0, 1)
            tint = tint + patina[:, :, None] * (np.array([0.19, 0.55, 0.49]) - tint)
        elif key == "bark":
            a, b = (x * 6 + y * 4 + 0.02 * grain) % 1, (x * 6 - y * 4 + 0.02 * grain) % 1
            tone += 0.25 * (a - b) - 0.25 * ((a < 0.1) | (b > 0.9)) + 0.08 * grain
        elif key in ("leaf", "pine", "sage"):
            tone += 0.32 * x - 0.07 + 0.11 * np.sin(38 * pi * (x - 0.23 * y)) - 0.1 * y
            tint = np.where((y < 0.045)[:, :, None], np.array([0.78, 0.81, 0.28]), tint)
        slot = np.s_[
            (i // cols) * size : (i // cols + 1) * size, (i % cols) * size : (i % cols + 1) * size
        ]
        rgb[slot][:, :, :3] = np.clip((np.round(tone * 32) / 32)[:, :, None] * tint, 0, 1)
        rgb[slot][:, :, 3] = 1
        orm[slot][:, :, 1] = np.round(np.clip(rough + 0.035 * cloud, 0.1, 1) * 31) / 31
        orm[slot][:, :, 2] = metal

    mat = bpy.data.materials.new(name + "_PBR")
    mat.use_nodes = True
    mat.use_backface_culling = name != "palm_tree_hero"
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    for label, pixels in [("MR", orm), ("Albedo", rgb)]:
        tex = nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.new(name + "_" + label, w, h, alpha=False)
        img.colorspace_settings.name = "Non-Color" if label == "MR" else "sRGB"
        img.pixels.foreach_set(pixels.ravel())
        img.pack()
        tex.image = img
        if label == "MR":
            split = nodes.new("ShaderNodeSeparateColor")
            links.new(tex.outputs[0], split.inputs[0])
            for idx, channel in [(1, "Roughness"), (2, "Metallic")]:
                links.new(split.outputs[idx], shader.inputs[channel])
        else:
            links.new(tex.outputs[0], shader.inputs["Base Color"])
            nodes.active = tex
    return mat


class Surface:
    def __init__(self):
        self.vertices = {}
        self.faces = []
        self.tiles = []
        self.coords = []
        self.angle = 0

    def face(self, key, points, uv=None):
        if key not in self.tiles:
            self.tiles.append(key)
        if uv is None:
            # Dominant-axis planar charts for caps, trim and architecture.
            p = np.array(points)
            axis = np.argmax(abs(np.cross(p[1] - p[0], p[2] - p[0])))
            chart = np.delete(p, axis, axis=1)
            uv = (chart - chart.min(axis=0)) / np.ptp(chart, axis=0)
        c, s = cos(self.angle), sin(self.angle)
        face = []
        for (x, y, z), (u, v) in zip(points, uv):
            pos = tuple(round(float(n), 6) for n in (x * c - y * s, x * s + y * c, z))
            face.append(self.vertices.setdefault(pos, len(self.vertices)))
            self.coords.append((self.tiles.index(key), u, v))
        assert len(set(face)) == len(points), (key, points)
        self.faces.append(face)

    def solid(self, key, bottom, top, skip=()):
        self.face(key, bottom[::-1])
        self.face(key, top)
        for j in range(len(top)):
            if j in skip:
                continue
            self.face(key, [bottom[j - 1], bottom[j], top[j], top[j - 1]])

    def box(self, key, x, y, z, width, depth, height):
        base = [
            (x + i * width / 2, y + j * depth / 2, z)
            for i, j in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        ]
        self.solid(key, base, [(a, b, z + height) for a, b, _ in base])

    def lathe(self, n, profile, center=(0, 0), repeats=4, path=None):
        """Each row gives height, radius and surface from previous row."""
        last = []
        for k, (z, r, key) in enumerate(profile):
            x, y = path(z) if path else center
            ring = [(x + r * cos(tau * i / n), y + r * sin(tau * i / n), z) for i in range(n)]
            if not k:
                self.face(profile[1][2], ring[::-1])
            else:
                for j in range(n):
                    u = (j * repeats % n) / n
                    end = u + repeats / n
                    pts = [last[j - 1], last[j], ring[j], ring[j - 1]]
                    self.face(key, pts, [(u, 0), (end, 0), (end, 1), (u, 1)])
            last = ring
        self.face(key, ring)

    def post(self, key, x, y, z, radius, height, n=8):
        self.lathe(n, [(z, radius, None), (z + height, radius, key)], (x, y), 1)

    def arch(self, key, x, y, z, r, depth, thickness, steps=12, lintel=None):
        # Extrude an annular arch or the spandrel up to a level cornice.
        for j in range(steps):
            a, b = j * pi / steps, (j + 1) * pi / steps

            def edge(t, outer):
                radius = r + (thickness if outer and lintel is None else 0)
                return (x + radius * cos(t), lintel if outer and lintel else z + radius * sin(t))

            outline = [edge(a, False), edge(a, True), edge(b, True), edge(b, False)]
            # x,z counterclockwise viewed from -Y
            self.solid(
                key,
                [(u, y + depth / 2, v) for u, v in outline],
                [(u, y - depth / 2, v) for u, v in outline],
                skip=([1] if j else []) + ([3] if j + 1 < steps else []),
            )

    def export(self, name):
        height, budget, seed, _ = HEROES[name]
        points = np.array(list(self.vertices))
        points[:, 2] -= points[:, 2].min()
        points *= height / points[:, 2].max()
        mesh = bpy.data.meshes.new("SM_" + name)
        # Remove both sides of shared partitions between adjoining solids.
        partitions = {}
        offset = 0
        for face in self.faces:
            key = tuple(sorted(face))
            if key in partitions:
                del partitions[key]
            else:
                partitions[key] = (face, self.coords[offset : offset + len(face)])
            offset += len(face)
        mesh.from_pydata(points.tolist(), [], [f for f, _ in partitions.values()])
        mesh.update()
        assert not mesh.validate(verbose=True)
        assert len(self.tiles) <= 16
        rows = 2 if len(self.tiles) <= 8 else 4
        uv = mesh.uv_layers.new(name="UVMap")
        for loop, (tile, u, v) in zip(
            uv.data, (p for _, chart in partitions.values() for p in chart), strict=True
        ):
            loop.uv = ((tile % 4 + 0.05 + 0.9 * u) / 4, (tile // 4 + 0.05 + 0.9 * v) / rows)
        mesh.calc_loop_triangles()
        for tri in mesh.loop_triangles:
            a, b, c = [uv.data[j].uv for j in tri.loops]
            assert tri.area > 0 and abs((b - a).cross(c - a)) > 1e-12
            assert all(0 <= t <= 1 for p in (a, b, c) for t in p)
        print(name, len(mesh.loop_triangles), "triangles", self.tiles, flush=True)
        assert len(mesh.loop_triangles) <= budget
        mesh.materials.append(bake(name, self.tiles, seed))
        obj = bpy.data.objects.new(name, mesh)
        col = bpy.data.collections.new("COL_" + name)
        bpy.context.scene.collection.children.link(col)
        col.objects.link(obj)
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        out = ROOT / "art/exports" / (name + ".glb")
        bpy.ops.export_scene.gltf(
            filepath=str(out),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_animations=False,
        )
        copy = ROOT / "game/assets/models" / out.name
        shutil.copyfile(out, copy)
        digest = hashlib.sha256(out.read_bytes()).hexdigest()
        assert digest == hashlib.sha256(copy.read_bytes()).hexdigest()
        print(name, digest)


def lighthouse(m, cut):
    # Remove the presentation plinth and robustly fit a taper through the
    # masonry, rejecting projections such as the doorway and gallery.
    def radius(z):
        p = cut(z)
        return np.median(np.linalg.norm(p - np.median(p, axis=0), axis=1))

    levels = np.linspace(1.3, 7.2, 16)
    slope, intercept = np.polyfit(levels, [radius(z) for z in levels], 1)
    base = np.clip(intercept, 2.2, 3.45)
    taper = np.clip(slope, -0.09, -0.035)

    def wall(z):
        return base + taper * z

    tower = [
        (0, base + 0.34, None),
        (0.19, base + 0.34, "shade"),
        (0.27, base + 0.27, "stone"),
        (0.89, base + 0.27, "stone"),
        (0.99, base + 0.2, "trim"),
        (1.05, wall(1.05), "red"),
    ]
    for i in range(5):
        z = 1.05 + (i + 1) * 1.58
        tower.append((z, wall(z), "chalk" if i % 2 == 0 else "red"))
    r = wall(8.95)
    tower.extend(
        [
            (8.67, r + 0.19, "red"),
            (8.81, r + 0.19, "red"),
            (8.86, r + 0.06, "shade"),
            (9.55, r + 0.06, "red"),
            (9.87, r + 0.52, "red"),
            (10, r + 0.52, "iron"),
            (10.12, r + 0.47, "trim"),
        ]
    )
    m.lathe(32, tower, repeats=8)
    # Gallery and pierced iron railing
    for z in [10.56, 11.02]:
        for i in range(24):
            m.angle = i * tau / 24
            m.box(
                "iron",
                0,
                -(r + 0.29) * cos(pi / 24),
                z,
                2 * (r + 0.29) * sin(pi / 24) + 0.025,
                0.075,
                0.065,
            )
    for i in range(24):
        m.angle = (i + 0.5) * tau / 24
        m.post("iron", 0, -r - 0.29, 10.1, 0.048, 0.99, 6)
    m.angle = 0
    lamp = np.clip(radius(12), 0.9, 1.32)
    m.lathe(
        16,
        [
            (10.11, lamp + 0.15, None),
            (10.48, lamp + 0.15, "red"),
            (10.56, lamp + 0.19, "brass"),
            (10.67, lamp, "iron"),
            (12.22, lamp, "light"),
            (12.29, lamp + 0.2, "iron"),
            (12.41, lamp + 0.2, "brass"),
            (12.47, lamp + 0.08, "copper"),
        ]
        + [
            (12.47 + 0.94 * sin(i * 0.28), (lamp + 0.08) * cos(i * 0.28), "copper")
            for i in range(1, 6)
        ]
        + [
            (13.47, 0.22, "brass"),
            (13.6, 0.12, "iron"),
            (13.73, 0.17, "brass"),
            (14, 0.025, "brass"),
        ],
    )
    for i in range(8):
        m.angle = i * tau / 8
        m.post("iron", 0, -lamp, 10.57, 0.062, 1.7, 6)
    m.lathe(16, [(11.33, lamp + 0.034, None), (11.385, lamp + 0.034, "iron")])
    # Arched entrance with fanlight and projecting stairs
    m.angle = 0
    y = -wall(2)
    m.box("blue", 0, y, 0.93, 1.38, 0.34, 2.02)
    m.post("brass", 0.43, y - 0.19, 1.85, 0.08, 0.12)
    m.arch("trim", 0, y, 2.94, 0.69, 0.55, 0.2)
    for j in range(12):
        m.face(
            "glass",
            [(0, y - 0.16, 2.94)]
            + [
                (0.7 * cos(k * pi / 12), y - 0.16, 2.94 + 0.7 * sin(k * pi / 12))
                for k in (j, j + 1)
            ],
        )
    for sign in [-1, 1]:
        m.box("trim", sign * 0.79, y, 0.95, 0.2, 0.55, 2)
        m.box("stone", sign * 0.79, y, 2.88, 0.33, 0.65, 0.16)
    for i in range(5):
        m.box("stone" if i % 2 else "trim", 0, -base - 0.42 - i * 0.32, 0, 2.08, 0.74, 1 - i * 0.2)
    for i in range(4):
        m.angle = i * pi / 2
        for z in [5.67, 8.98] if i == 0 else [1.53, 5.67, 8.98]:
            y = -wall(z)
            h = 0.46 if z > 8 else 0.97
            m.box("iron", 0, y, z, 0.61, 0.31, h)
            m.box("blue", 0, y - 0.16, z + 0.07, 0.46, 0.035, h - 0.14)
            m.box("trim", 0, y - 0.08, z - 0.06, 0.79, 0.42, 0.12)
            m.box("iron", 0, y - 0.19, z + h * 0.48, 0.54, 0.04, 0.045)


def palm(m, cut):
    # Trace the shaft below the canopy, smooth its centerline, then introduce
    # a coastal wind bend. Keep the pivot at the foot for course placement.
    shaft = sections("palm_tree_hero_coarse")
    samples = np.linspace(0.55, 2.3, 18)
    centers, widths = [], []
    for z in samples:
        p = shaft(z)
        low, high = np.percentile(p, [5, 95], axis=0)
        centers.append((low + high) / 2)
        widths.append(np.mean(high - low) / 2)
    arc = np.polyfit(samples, centers, 2)
    width = np.clip(np.median(widths), 0.22, 0.36)

    def axis(z):
        t = z / 5.15
        x, y = 0.38 * np.tanh((arc[0] * z * z + arc[1] * z) / 0.48)
        return (
            1.55 * t * t * (3 - 2 * t) + 0.48 * sin(t * pi) + 0.5 * x,
            0.29 * sin(pi * t) + 0.38 * y,
        )

    profile = [(0, width * 1.55, None)]
    for i in range(14):
        z = (i + 1) * 0.34
        r = width * (1.18 - 0.39 * z / 4.76 + 0.34 * np.exp(-z * 3))
        profile.extend([(z - 0.06, r, "bark"), (z, r + 0.037, "bark")])
    profile.extend(
        [(4.97, width * 1.55, "bark"), (5.28, width * 1.32, "bark"), (5.42, 0.12, "leaf")]
    )
    m.lathe(10, profile, repeats=2, path=axis)
    x, y = axis(5.15)
    for i in range(6):
        a = i * tau / 6
        z = 4.62 + 0.07 * sin(7 * a)
        m.lathe(
            6,
            [(z, 0.05, None), (z + 0.23, 0.16, "dates"), (5.08, 0.08, "dates")],
            (x + width * 1.21 * cos(a), y + width * 1.21 * sin(a)),
            2,
        )

    # Folded, slotted pinnae. Each leaflet shares its base with the central
    # spine and twists down toward the tip. Both sides render in Godot.
    rng = np.random.default_rng(73)
    crown = np.vstack([cut(z) for z in np.arange(2.8, 6.3, 0.2)])
    theta = np.arctan2(crown[:, 1], crown[:, 0])
    for layer, (count, reach, lift, fall) in enumerate(
        [(8, 2.98, 1.95, 3.22), (7, 3.26, 3.27, 3.27), (6, 2.56, 3.88, 2.84), (4, 1.48, 3.76, 1.79)]
    ):
        for j in range(count):
            a = j * tau / count + layer * 2.4 + rng.uniform(-0.13, 0.13)
            d = Vector((cos(a), sin(a), 0))
            side = Vector((-sin(a), cos(a), 0))
            sector = crown[np.cos(theta - a) > 0.985]
            envelope = np.percentile(np.linalg.norm(sector, axis=1), 97)
            L = reach * float(np.clip(envelope / 3.52, 0.83, 1.14))
            bend = rng.uniform(-0.47, 0.47)
            drop = fall * rng.uniform(0.92, 1.09)
            origin = Vector((x, y, 5.04 + layer * 0.09))
            color = ["pine", "leaf", "leaf", "sage", "sage"][layer + (j % 3 == 0)]
            frond(m, origin, L, d, bend, side, lift, drop, reach, color)


def frond(m, origin, L, d, bend, side, lift, drop, reach, color):
    def leaf(t, offset=0):
        center = origin + L * t * d + (bend * t * t) * side
        center.z += lift * t - drop * t * t
        spread = (0.014 + 0.36 * sin(pi * t) ** 0.77) * (L / reach) ** 0.4
        return center + offset * spread * side - Vector((0, 0, abs(offset) * spread * 0.54))

    for i in range(10):
        u, v = i / 10, (i + 1) / 10
        for sign in (-1, 1):
            # Gaps taper into a continuous central fold.
            part = sign * 0.26
            tip = min(1, v + 0.06)
            pts = [
                leaf(u),
                leaf(v),
                leaf(v, part),
                leaf(tip, sign),
                leaf(u + 0.07, sign * 0.91),
                leaf(u, part),
            ]
            coords = [(u, 0), (v, 0), (v, 0.26), (tip, 1), (u + 0.07, 0.91), (u, 0.26)]
            for indices in [(0, 1, 2, 5), (5, 2, 3, 4)]:
                order = indices if sign > 0 else indices[::-1]
                m.face(color, [pts[k] for k in order], [coords[k] for k in order])


def roof(m, x, y, z, w, d, rise):
    """Hipped roof with barrel tiles, ridge caps and projecting fascia."""
    m.box("shade", x, y, z - 0.15, w - 0.18, d - 0.18, 0.17)
    m.box("ridge", x, y, z, w, d, 0.13)
    high = z + 0.13 + rise
    ridge = max(0.31, (w - d) / 2 + 0.56)
    corners = [
        (x + sx * w / 2, y + sy * d / 2, z + 0.13)
        for sx, sy in [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    ]
    peaks = [(x - ridge, y, high), (x + ridge, y, high)]

    def cap(a, b, r):
        direction = (Vector(b) - Vector(a)).normalized()
        side = direction.cross(Vector((0, 0, 1))).normalized()
        up = direction.cross(side)
        ring = [r * (side * cos(tau * i / 6) + up * sin(tau * i / 6)) for i in range(6)]
        m.solid("ridge", [Vector(a) + v for v in ring], [Vector(b) + v for v in ring])

    cap(*peaks, 0.12)
    for j in range(4):
        a, b = corners[j], corners[(j + 1) % 4]
        p, q = peaks[j in (1, 2)], peaks[j in (0, 1)]
        cap(a, p, 0.093)
        if p == q:
            m.face("tile", [a, b, p], [(0, 0), (1, 0), (0.5, 1)])
        else:
            m.face(
                "tile", [a, b, q, p], [(0, 0), (1, 0), (0.5 + ridge / w, 1), (0.5 - ridge / w, 1)]
            )
            # Raised rows of rounded tiles on the long slopes.
            rows = 12 if w > 5 else 5
            for i in range(rows):
                t = (i + 0.5) / rows
                start = Vector(a).lerp(Vector(b), t)
                end = start.copy()
                end.y = y
                end.z = high
                fraction = min(1, min(t, 1 - t) * w / (w / 2 - ridge))
                cap(start, start.lerp(end, fraction), 0.045)


def window(m, x, y, z, h=1.34, shutters=True):
    m.box("trim", x, y, z - 0.08, 1.09, 0.19, h + 0.18)
    m.box("glass", x, y - 0.078, z, 0.9, 0.12, h)
    m.box("trim", x, y - 0.14, z, 0.054, 0.06, h)
    m.box("trim", x, y - 0.14, z + h * 0.58, 0.91, 0.06, 0.053)
    m.box("trim", x, y - 0.08, z - 0.12, 1.32, 0.39, 0.12)
    if shutters:
        for s in (-1, 1):
            m.box("shutter", x + s * 0.76, y - 0.07, z - 0.035, 0.42, 0.13, h + 0.07)


def loggia(m, x, front, width, floor, ceiling, balcony):
    bay = (width - 0.36) / 3
    radius = (bay - 0.36) / 2
    spring = ceiling - radius - 0.22
    for i in range(4):
        cx = x + (i - 1.5) * bay
        m.box("trim", cx, front, floor, 0.36, 0.42, spring - floor)
        m.box("stone", cx, front, spring, 0.36, 0.42, ceiling - spring)
        m.box("trim", cx, front, floor, 0.49, 0.54, 0.35)
        m.box("trim", cx, front, spring - 0.15, 0.52, 0.56, 0.15)
        if i == 3:
            break
        mid = cx + bay * 0.5
        m.arch("stone", mid, front, spring, radius, 0.42, 0, lintel=ceiling)
        m.arch("trim", mid, front - 0.21, spring, radius, 0.11, 0.135)
        m.box("trim", mid, front - 0.23, spring + radius - 0.05, 0.21, 0.19, 0.235)
        if balcony:
            m.box("trim", mid, front, floor + 0.78, bay - 0.3, 0.28, 0.12)
            m.box("stone", mid, front, floor, bay - 0.32, 0.25, 0.18)
            for j in range(6):
                m.box("trim", mid + (j - 2.5) * radius / 3, front, floor + 0.18, 0.106, 0.14, 0.6)


def prepare():
    CACHE.mkdir(exist_ok=True)
    (CACHE / ".gitignore").write_text("*\n")
    for name in HEROES:
        generate(name)


def villa(m, cut):
    # Square up the sculpt's two storeys in plan. Reject projecting eaves,
    # steps and small islands by fitting to central percentiles.
    lower = np.vstack([cut(z) for z in (1.1, 1.7, 2.35)])
    upper = np.vstack([cut(z) for z in (4.4, 5.1, 5.65)])

    def span(p, angle):
        rot = np.array([[cos(angle), -sin(angle)], [sin(angle), cos(angle)]])
        low, high = np.percentile(p @ rot, [2, 98], axis=0)
        return high - low

    yaw = min(np.linspace(-pi / 4, pi / 4, 91), key=lambda a: np.prod(span(lower, a)))
    w, d = span(lower, yaw)
    upper_w, upper_d = span(upper, yaw)
    w = float(np.clip(w * 1.42, 8.7, 11))
    d = float(np.clip(d, 5.8, 8.4))
    main = float(np.clip(upper_w * 1.05, 6.15, w - 2.5))
    d = 0.75 * d + 0.25 * float(np.clip(upper_d, d - 0.92, d))
    side = w - main
    x = -side / 2
    front = -d / 2
    rear = d / 2
    edge = front + 0.29
    inset = front + 1.84
    center = (inset + rear) / 2
    # Stone plinth and projecting course at the balcony level.
    m.box("shade", 0, 0, 0, w + 0.18, d + 0.18, 0.31)
    m.box("trim", 0, 0, 0.31, w + 0.28, d + 0.28, 0.14)
    m.box("stone", x, center, 0.45, main, rear - inset, 6.08)
    m.box("trim", x, 0, 3.19, main + 0.28, d + 0.38, 0.24)
    m.box("shade", x, 0, 3.12, main + 0.12, d + 0.22, 0.09)
    m.box("trim", x, 0, 6.4, main + 0.24, d + 0.31, 0.19)
    roof(m, x, 0, 6.63, main + 0.78, d + 0.77, 1.12)

    loggia(m, x, edge, main, 3.41, 6.41, True)
    for i in range(4):
        cx = x + (i - 1.5) * (main - 0.36) / 3
        m.lathe(
            8,
            [
                (0.45, 0.28, None),
                (0.68, 0.28, "trim"),
                (0.77, 0.18, "stone"),
                (2.91, 0.153, "trim"),
                (3.01, 0.26, "stone"),
                (3.16, 0.26, "trim"),
            ],
            (cx, edge),
        )
    for s in (-1, 1):
        m.box(
            "stone", x + s * (main / 2 - 0.18), (edge + inset) / 2, 3.41, 0.26, inset - edge, 0.72
        )
        m.box("trim", x + s * (main / 2 - 0.18), (edge + inset) / 2, 4.13, 0.31, inset - edge, 0.12)
    for i in (-1, 0, 1):
        cx = x + i * (main - 0.36) / 3
        window(m, cx, inset, 3.55, 2.23, False)
        if i:
            window(m, cx, inset, 1.17, 1.45, False)
    m.box("trim", x, inset, 0.45, 1.65, 0.3, 2.41)
    m.box("blue", x, inset - 0.16, 0.45, 1.36, 0.15, 2.27)
    for s in (-1, 1):
        m.box("shutter", x + s * 0.32, inset - 0.243, 0.57, 0.52, 0.04, 0.68)
        m.box("glass", x + s * 0.32, inset - 0.243, 1.46, 0.51, 0.04, 1.05)
        m.post("brass", x + s * 0.1, inset - 0.253, 1.28, 0.046, 0.15, 6)
    for i in range(3):
        m.box("stone", x, front - 0.16 - 0.33 * i, 0, 1.92 + i * 0.18, 0.37, 0.45 - 0.15 * i)

    # Recessed wing with a walk-out roof terrace.
    sx = main / 2
    setback = front + 0.68
    m.box("stone", sx, (setback + rear) / 2, 0.45, side, rear - setback, 2.8)
    m.box("trim", sx, (setback + rear) / 2, 3.22, side + 0.21, rear - setback + 0.27, 0.19)
    wall = front + 2.25
    m.box("stone", sx, (wall + rear) / 2, 3.41, side, rear - wall, 2.6)
    roof(m, sx + 0.04, (wall + rear) / 2, 6.05, side + 0.46, rear - wall + 0.5, 0.67)
    window(m, sx, setback, 1.04, 1.75)
    window(m, sx, wall, 3.57, 1.98)
    m.box("stone", sx, setback, 3.41, side, 0.26, 0.63)
    m.box("trim", sx, setback, 4.04, side + 0.1, 0.34, 0.14)
    m.box("stone", w / 2 - 0.12, (setback + wall) / 2, 3.41, 0.24, wall - setback, 0.63)
    m.box("trim", w / 2 - 0.12, (setback + wall) / 2, 4.04, 0.32, wall - setback, 0.14)

    m.angle = pi
    for cx in (x - main * 0.26, x + main * 0.26, sx):
        for z in (1.14, 4.14):
            window(m, -cx, -rear, z)
    for s in (-1, 1):
        m.angle = s * pi / 2
        for z in (1.13, 4.06):
            for y in (rear - 1.3, front + 3.29):
                if s == 1 and z > 4 and y < rear - 1.4:
                    continue
                window(m, s * y, -w / 2, z, 1.34, False)


def finish():
    if not bpy.app.background:
        raise RuntimeError("Use background Blender to isolate the working scene")
    for name, build in {
        "coastal_lighthouse": lighthouse,
        "palm_tree_hero": palm,
        "coastal_villa": villa,
    }.items():
        bpy.ops.wm.read_factory_settings(use_empty=True)
        model = Surface()
        build(model, sections(name))
        model.export(name)


def verify():
    for name, (_, budget, _, _) in HEROES.items():
        result = subprocess.check_output(
            [
                BIN / "smitharness-tool",
                "blender-verify",
                "--repo",
                ROOT,
                "--glb",
                "art/exports/" + name + ".glb",
                "--max-triangles",
                str(budget),
            ],
            text=True,
        )
        print(result)
        report = json.loads(result)
        assert report["passed"] and report["has_uv"] and report["has_pbr_material"]
        assert report["preview_png"] == "art/previews/" + name + ".png"


if __name__ == "__main__":
    if "--finish" in sys.argv:
        finish()
    else:
        prepare()
        if "--generate" not in sys.argv:
            if "bpy" in sys.modules:
                finish()
            else:
                subprocess.run(
                    [
                        BLENDER,
                        "--background",
                        "--factory-startup",
                        "--python-exit-code",
                        "1",
                        "--python",
                        __file__,
                        "--",
                        "--finish",
                    ],
                    check=True,
                )
            verify()
