"""Blender 5.3 --background --factory-startup --python art/blender/build_coast_props.py

Append -- --previews to render four-angle sheets from the existing exports.
Metres, Z up, front -Y (+Z in Godot). Center the gates across the route.
Each build uses one identity mesh and only its own material slots.
"""
from math import cos, sin, tau, ceil, sqrt
from pathlib import Path
import shutil
import sys

import bpy
from mathutils import Vector as V

ROOT = Path(__file__).resolve().parents[2]
INK, WHITE, STEEL, ORANGE, GOLD, RED, SHADE, BLUE, SKY, MINT, BARK, NUT, LEAF, LIME, JADE = range(15)
PALETTE = [
    ('AtlanticInk', '142B46', .15, .49),
    ('Porcelain', 'FFFDF5', 0, .36),
    ('BrushedDrive', 'B1C7D4', 1, .4),
    ('SignalOrange', 'FF7215', 0, .34),
    ('Sunburst', 'FFCF36', 0, .28),
    ('RaceRed', 'ED372C', .12, .36),
    ('OxideSteel', 'A62D26', .45, .48),
    ('RegattaCanvas', '1261C6', 0, .8),
    ('AzureCanvas', '18ABED', 0, .8),
    ('SeaGlass', '42E6C0', .1, .3),
    ('PalmBark', 'BB7F4A', 0, .87),
    ('Coconut', '784027', 0, .83),
    ('PalmLeaf', '42AD54', 0, .72),
    ('PalmTip', '96CE43', 0, .7),
    ('PalmShadow', '137654', 0, .78),
]


def material(slot):
    name, color, metal, rough = PALETTE[slot]
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    rgb = [int(color[i:i+2], 16)/255 for i in (0, 2, 4)]
    mat.diffuse_color = [((c+.055)/1.055)**2.4 if c > .04045 else c/12.92 for c in rgb]+[1]
    shader = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Metallic'].default_value = metal
    shader.inputs['Roughness'].default_value = rough
    return mat


class Prop:
    def __init__(self):
        self.points, self.faces, self.colors = [], [], []

    def face(self, indices, color):
        self.faces.append(indices)
        self.colors.append(color)

    def loft(self, rings, color):
        n = len(rings[0])
        a = len(self.points)
        self.points.extend(p for ring in rings for p in ring)
        self.face(list(reversed(range(a, a+n))), color(0, 0) if callable(color) else color)
        for i in range(len(rings)-1):
            for j in range(n):
                k = (j+1) % n
                self.face([a+j, a+k, a+k+n, a+j+n], color(i, j) if callable(color) else color)
            a += n
        self.face(list(range(a, a+n)), color(len(rings)-2, 0) if callable(color) else color)

    def lathe(self, x, y, profile, colors, n=10):
        self.loft([[(x+r*cos(tau*j/n), y+r*sin(tau*j/n), z) for j in range(n)]
                   for z, r in profile], lambda i, j: colors[i])

    def beam(self, start, end, width, depth, color):
        t = (V(end)-V(start)).normalized()
        u = t.cross(V((0, 0, 1)) if abs(t.z) < .99 else V((0, 1, 0))).normalized()
        v = t.cross(u)
        self.loft([[V(p)+u*(i*width/2)+v*(j*depth/2) for i, j in CORNERS]
                   for p in (start, end)], color)

    def box(self, x, y, z, w, d, h, color):
        self.beam((x, y, z-h/2), (x, y, z+h/2), w, d, color)

    def mark(self, x, y, z, w, h, color, slant=0):
        # Printed graphics, offset from the substrate and facing the reader.
        side = 1 if y < 0 else -1
        a = len(self.points)
        self.points.extend((side*(x+i*w/2+j*slant/2), y, z+j*h/2) for i, j in CORNERS)
        self.face(list(range(a, a+4)), color)

    def label(self, word, x, y, z, unit, color, italic=0):
        for i, char in enumerate(word):
            cx = x+(i-(len(word)-1)/2)*4*unit
            if char == 'N':
                # Clip the diagonal to the two vertical stems.
                side = 1 if y < 0 else -1
                a = len(self.points)
                self.points.extend((side*(cx+(u+italic*v)*unit), y, z+v*unit)
                                   for u, v in [(-.5, .55), (.5, -2.5), (.5, -.55), (-.5, 2.5)])
                self.face(list(range(a, a+4)), color)
            for left, bottom, w, h in GLYPHS[char]:
                dz = bottom+h/2-2.5
                self.mark(cx+(left+w/2-1.5+italic*dz)*unit, y, z+dz*unit,
                          w*unit, h*unit, color, italic*h*unit)

    def emit(self, name, budget):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        assert not mesh.validate()
        slots = sorted(set(self.colors))
        for slot in slots:
            mesh.materials.append(material(slot))
        # Pack individual flat facets in padded cells, projecting along dominant normal.
        uv = mesh.uv_layers.new()
        grid = ceil(sqrt(len(self.faces)))
        for f, color in zip(mesh.polygons, self.colors):
            f.material_index = slots.index(color)
            axis = max(range(3), key=lambda k: abs(f.normal[k]))
            axes = [(axis+1)%3, (axis+2)%3]
            for k, dim in enumerate(axes):
                coords = [self.points[v][dim] for v in f.vertices]
                low, span = min(coords), max(coords)-min(coords)
                cell = f.index % grid if k == 0 else f.index // grid
                for loop, val in zip(f.loop_indices, coords):
                    frac = (val-low)/span
                    if k == 0 and f.normal[axis] < 0:
                        frac = 1-frac
                    uv.data[loop].uv[k] = (cell+.04+.92*frac)/grid
        mesh.update()
        assert abs(min(v.co.z for v in mesh.vertices)) < 1e-6
        assert len(mesh.loop_triangles) <= budget
        assert all(t.area > 0 for t in mesh.loop_triangles)
        print(name, len(mesh.loop_triangles), [m.name for m in mesh.materials])
        obj = bpy.data.objects.new(name, mesh)
        collection = bpy.data.collections.new('COL_'+name)
        bpy.context.scene.collection.children.link(collection)
        collection.objects.link(obj)
        return obj


CORNERS = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
# Signwriter's grid. Each stroke is (left, bottom, width, height).
TOP, MID, BASE = (0, 4, 3, 1), (0, 2, 3, 1), (0, 0, 3, 1)
UL, UR, LL, LR = (0, 3, 1, 1), (2, 3, 1, 1), (0, 1, 1, 1), (2, 1, 1, 1)
L, R = (0, 0, 1, 5), (2, 0, 1, 5)
GLYPHS = {
    '1': [(1, 1, 1, 4), UL, BASE],
    '2': [TOP, UR, MID, LL, BASE],
    '3': [TOP, UR, MID, LR, BASE],
    '4': [(0, 3, 1, 2), (0, 2, 2, 1), R],
    '5': [TOP, UL, MID, LR, BASE],
    '6': [TOP, UL, MID, LL, LR, BASE],
    'F': [L, (1, 4, 2, 1), (1, 2, 1.6, 1)],
    'I': [TOP, (1, 1, 1, 3), BASE],
    'N': [L, R],
    'S': [TOP, UL, MID, LR, BASE],
    'H': [L, R, (1, 2, 1, 1)],
    'A': [TOP, UL, UR, MID, (0, 0, 1, 2), (2, 0, 1, 2)],
    'D': [L, (1, 4, 1.5, 1), (1, 0, 1.5, 1), (2, 1, 1, 3)],
    'G': [TOP, (0, 1, 1, 3), BASE, LR, (1, 2, 2, 1)],
    'E': [L, (1, 4, 2, 1), (1, 2, 2, 1), (1, 0, 2, 1)],
    'L': [L, (1, 0, 2, 1)],
}


def swim_buoy(p):
    p.lathe(0, 0, [(0, .38), (.08, .48), (.14, .48), (.18, .43), (.35, .4),
                   (.53, .36), (.76, .3), (.87, .19), (.9, .105)],
            [INK, ORANGE, ORANGE, ORANGE, WHITE, ORANGE, ORANGE, WHITE], 12)
    p.lathe(0, 0, [(.89, .098), (.95, .098), (.97, .076), (1.12, .076),
                   (1.16, .045)], [INK, WHITE, GOLD, GOLD], 8)


def transition_rack(p):
    p.beam((-1.97, 0, .99), (1.97, 0, .99), .085, .09, STEEL)
    for x in (-1.83, 1.83):
        p.box(x, 0, .995, .16, .15, .15, ORANGE)
        for s in (-1, 1):
            p.beam((x, s*.49, .04), (x, 0, 1.01), .065, .065, STEEL)
            p.box(x, s*.49, .045, .21, .21, .09, INK)
        p.box(x, 0, .27, .05, .77, .045, STEEL)
    for i in range(6):
        x = (i-2.5)*.58
        p.box(x, 0, .99, .12, .106, .106, ORANGE)
        p.box(x, 0, .797, .31, .056, .31, INK)
        for s in (-1, 1):
            p.label(str(i+1), -s*x, s*.031, .797, .046, WHITE)


def coastal_bridge_arch(p):
    # Twin parabolic ribs with a Warren web and overhead lateral bracing.
    for y in (-2, 2):
        def node(i, upper):
            x = (i-6)*1.05
            return (x, y, .54+(7.25-5.9*(x/6.3)**2)+upper*1.12)
        for i in range(13):
            a, b = node(i, 0), node(i, 1)
            if i < 12:
                for layer in (0, 1):
                    p.beam(node(i, layer), node(i+1, layer), .41, .32, RED)
                p.beam(node(i, i%2), node(i+1, 1-i%2), .21, .18, SHADE)
            if i%2 == 0:
                p.beam(a, b, .26, .19, RED)
                p.box(*b, .39, .44, .38, SHADE)
            if i in (0, 12):
                x = a[0]
                p.box(x, y, .33, 1.3, 1.46, .66, STEEL)
                p.box(x, y, .73, 1.04, 1.11, .2, INK)
                p.box(x, y, 1.86, .63, .65, 2.13, RED)
                p.box(x, y, 1.14, .68, .7, .22, WHITE)
    for i in range(0, 13, 2):
        x, _, z = node(i, 1)
        p.box(x, 0, z, .27, 4, .27, RED)
        if i < 12:
            x2, _, z2 = node(i+2, 1)
            s = (-1)**(i//2)
            p.beam((x, s*2, z), (x2, -s*2, z2), .16, .16, SHADE)


def palm_tree(p):
    rings = []
    for i in range(13):
        t = i/12
        x, z = 1.15*sin(t*1.85)**2, 5.5*t
        r = .22-.09*t+.15*(1-t)**10
        rings.append([(x+r*cos(tau*j/8), r*sin(tau*j/8), z) for j in range(8)])
    p.loft(rings, lambda i, j: NUT if (i+j//3)%5 == 0 else BARK)
    crown = V((x, 0, z))
    for i in range(4):
        a = i*tau/4+.36
        p.lathe(x+.23*cos(a), .23*sin(a), [(5.01, .07), (5.19, .17), (5.38, .09)],
                [NUT, BARK], 5)
    # Folded, tapering blades with staggered notches along both edges.
    for i in range(13):
        high = i >= 8
        a = i*2.39996 if high else i*tau/8
        along, across = V((cos(a), sin(a), 0)), V((-sin(a), cos(a), 0))
        length = (2.1 if high else 2.95)+.24*sin(i*4)
        drop = (.15 if high else 1.45)+.32*cos(i*3)
        rings = []
        for j, t in enumerate((0, .28, .51, .57, .77, .81, 1)):
            c = crown+along*(t*length)+V((0, 0, 4.5*t*(1-t)-drop*t))
            w = .032+.44*sin(t*3.14159)**.7
            left = w*(.33 if j == 3 else 1)
            right = w*(.4 if j == 5 else 1)
            rings.append([c+across*left, c+V((0, 0, -.13*w)), c-across*right,
                          c+V((0, 0, .43*w))])
        p.loft(rings, lambda k, side: (LEAF if high else JADE) if side < 2 else
               (LIME if high or (i+side)%4 == 0 else LEAF))


def aid_station(p):
    def rect(z, w, d):
        return [(i*w, j*d, z) for i, j in CORNERS]
    p.loft([rect(2.12, 1.75, 1.23), rect(2.18, 1.75, 1.23),
            rect(2.51, 1.75, 1.23), rect(3.18, .81, .06)],
           lambda i, j: WHITE if i == 0 else SKY if i == 2 and j%2 else BLUE)
    for i, j in CORNERS:
        x, y = i*1.58, j*1.1
        p.box(x, y, 1.1, .06, .06, 2.2, STEEL)
        p.box(x, y, .09, .17, .17, .18, INK)
        p.beam((x, y, 1.74), (x-i*.45, y, 2.18), .04, .04, STEEL)
        p.box(i*1.15, -.56+j*.26, .43, .072, .072, .86, STEEL)
    p.box(0, -.56, .86, 2.72, .76, .1, WHITE)
    p.box(0, -.918, .55, 2.7, .04, .53, BLUE)
    for s in (-1, 1):
        p.label('AID', 0, s*1.235, 2.345, .052, WHITE, .09)
        for x in (-.51, .51):
            p.mark(x, s*1.235, 2.345, .22, .074, MINT)
            for t in (-1, 1):
                p.mark(x, s*1.235, 2.345+t*.074, .074, .074, MINT)
    p.mark(0, -.944, .55, .38, .13, WHITE)
    for s in (-1, 1):
        p.mark(0, -.944, .55+s*.13, .13, .13, WHITE)
        for i in range(6):
            p.lathe(-1.14+i*.25, -.56+s*.14,
                    [(.91, .052), (1.02, .07), (1.065, .077), (1.065, .063), (1.047, .061)],
                    [WHITE, SKY, WHITE, INK], 8)
    p.box(.84, -.52, .99, .71, .54, .16, ORANGE)
    p.box(.84, -.28, 1.25, .71, .05, .44, INK)
    p.label('GEL', .84, -.31, 1.348, .037, WHITE)
    for i in range(4):
        x = .59+i*.165
        p.box(x, -.625, 1.122, .129, .058, .18, ORANGE if i%2 else MINT)
        p.box(x, -.625, 1.226, .066, .048, .037, WHITE)


def finish_arch(p):
    for s in (-1, 1):
        x = s*4.65
        p.box(x, 0, .15, 1.46, 1.83, .3, INK)
        p.box(x, 0, .44, 1.21, 1.4, .28, RED)
        p.box(x, 0, 2.88, 1, 1, 4.6, RED)
        p.box(x, 0, 1.03, 1.04, 1.04, .18, WHITE)
        p.box(x, 0, 1.26, 1.04, 1.04, .09, WHITE)
        p.beam((x, 0, 3.3), (x-s*1.8, 0, 5.1), .54, .31, SHADE)
        for j in range(9):
            for i in range(3):
                if (i+j)%2:
                    for side in (-1, 1):
                        p.mark(side*x+(i-1)/3, side*.506, 1.65+j/3, 1/3, 1/3, WHITE)
    p.box(0, 0, 5.24, 10.6, 1.12, 1.5, RED)
    p.box(0, 0, 5.96, 10.66, 1.16, .12, WHITE)
    p.box(0, 0, 4.54, 10.66, 1.16, .12, INK)
    p.box(0, 0, 4.18, 2.94, .49, .7, INK)
    for side in (-1, 1):
        p.label('FINISH', 0, side*.568, 5.25, .212, WHITE, .12)
        for s in (-1, 1):
            for i in range(6):
                for j in range(4):
                    if (i+j)%2:
                        p.mark(s*(3.12+.325*i), side*.568, 4.765+j*.325, .325, .325, WHITE)
        # Unlit seven-segment placeholders, not a running race time.
        for i in range(6):
            x = (i-2.5)*.36+(i//2-1)*.2
            p.mark(x, side*.251, 4.18, .24, .07, GOLD)
        for x in (-.82, .82):
            for z in (4.08, 4.28):
                p.mark(x, side*.251, z, .075, .075, GOLD)


ASSETS = {swim_buoy: 500, transition_rack: 1000, coastal_bridge_arch: 2500,
          palm_tree: 1000, aid_station: 2500, finish_arch: 2500}


def build():
    for make, budget in ASSETS.items():
        if bpy.app.background:
            bpy.ops.wm.read_factory_settings(use_empty=True)
        name = make.__name__
        if name in bpy.data.objects:
            raise RuntimeError('Start from an empty scene')
        prop = Prop()
        make(prop)
        obj = prop.emit(name, budget)
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        out = ROOT/'art/exports'/(name+'.glb')
        bpy.ops.export_scene.gltf(filepath=str(out), export_format='GLB', export_yup=True,
                                  use_selection=True, export_apply=True,
                                  export_materials='EXPORT', export_animations=False)
        shutil.copyfile(out, ROOT/'game/assets/models'/out.name)


def preview(name):
    """Render the exported GLB at constant scale from four cardinal directions."""
    import numpy as np

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(ROOT/'art/exports'/(name+'.glb')))
    obj = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
    center = sum((obj.matrix_world @ V(c) for c in obj.bound_box), V())/8
    extent = max(obj.dimensions)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.world = bpy.data.worlds.new('Soft sky')
    scene.world.color = (.65, .71, .8)
    scene.view_settings.view_transform = 'AgX'
    bpy.ops.mesh.primitive_plane_add(size=extent*30, location=(0, 0, -.002))
    bpy.context.object.data.materials.append(material(WHITE))
    bpy.ops.object.light_add(type='SUN', rotation=(.56, -.48, -.25))
    sun = bpy.context.object
    sun.data.energy = 2.3
    sun.data.angle = .24
    bpy.ops.object.camera_add()
    cam = scene.camera = bpy.context.object
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = extent*1.28
    size = 512
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.resolution_percentage = 100
    sheet = np.zeros((2*size, 2*size, 4), dtype=np.float32)
    tile = ROOT/'art/previews'/('.'+name+'.png')
    scene.render.filepath = str(tile)
    for i in range(4):
        angle = i*tau/4
        cam.location = center+V((sin(angle), -cos(angle), .185))*extent*6
        cam.rotation_euler = (center-cam.location).to_track_quat('-Z', 'Y').to_euler()
        bpy.ops.render.render(write_still=True)
        frame = bpy.data.images.load(str(tile), check_existing=False)
        pixels = np.empty(size*size*4, dtype=np.float32)
        frame.pixels.foreach_get(pixels)
        x, y = i%2*size, (1-i//2)*size
        sheet[y:y+size, x:x+size] = pixels.reshape(size, size, 4)
        bpy.data.images.remove(frame)
    tile.unlink()
    image = bpy.data.images.new(name, width=size*2, height=size*2)
    image.pixels.foreach_set(sheet.ravel())
    image.filepath_raw = str(ROOT/'art/previews'/(name+'.png'))
    image.file_format = 'PNG'
    image.save()


if __name__ == '__main__':
    if bpy.app.background and '--previews' in sys.argv:
        for make in ASSETS:
            preview(make.__name__)
    else:
        build()
