"""Blender 5.3.1 --background --factory-startup --python art/blender/build_road_bike.py

Animation contract in Blender metres (construction below uses mm).
Like athlete_rig, forward -Y, left +X. Convert (x,y,z) to (x,z,-y)
in Godot, then yaw the pair 180 degrees to face course -Z.
FrontWheel (0,-.590,.340), RearWheel (0,.410,.340), radius .340.
Roll about local +X by distance/.340 radians. Handlebar turns about Z
(Godot Y) through (0,-.405,.900). Hood grips (+/-.195,-.590,.925).
Saddle contact (0,.170,.960). Crankset center (0,0,.270), radius .170.
Positive X rotation, left phase 0 at top dead center, right phase pi.
Pedal spindle centers (+/-.105,-.170*sin(phase),.270+.170*cos(phase)).
Counter-rotate PedalLeft and PedalRight by -crank angle for level shoes.
"""
from math import cos, sin, tau
from pathlib import Path
import shutil
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
PAINT, TIRE, RIM, METAL, WHITE, MINT = range(6)
FINISHES = [
    ('BikeFrame_Primary', 'FF573D', .12, .31),
    ('RoadRubber', '101521', 0, .81),
    ('CarbonRim', '293D56', .35, .32),
    ('BrushedDrive', 'B1C7D4', 1, .4),
    ('Porcelain', 'FFFDF5', 0, .36),
    ('SeaGlass', '42E6C0', .1, .3),
]


def finish(name, color, metal, rough):
    m = bpy.data.materials.new(name)
    rgb = [int(color[i:i+2], 16)/255 for i in (0,2,4)]
    m.diffuse_color = [((c+.055)/1.055)**2.4 if c > .04045 else c/12.92 for c in rgb]+[1]
    shader = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for k,v in [('Base Color',m.diffuse_color), ('Metallic',metal), ('Roughness',rough)]:
        shader.inputs[k].default_value = v
    return m


class Part:
    """One rigid mesh. UV strips share space across solid-color components."""
    def __init__(self, name, center=(0,0,0)):
        self.name, self.center = name, Vector(center)
        self.vertices, self.faces, self.uv, self.colors = [], [], [], []

    def loft(self, rings, color, closed=False):
        n, count = len(rings[0]), len(rings)
        start = len(self.vertices)
        self.vertices.extend((v-self.center)/1000 for ring in rings for v in ring)
        spans = count if closed else count-1
        for i in range(spans):
            a, b = start+i*n, start+((i+1)%count)*n
            for j in range(n):
                k = (j+1)%n
                self.faces.append((a+j,a+k,b+k,b+j))
                self.colors.append(color(i,j) if callable(color) else color)
                self.uv.extend([(i/spans,j/n), (i/spans,(j+1)/n),
                                ((i+1)/spans,(j+1)/n), ((i+1)/spans,j/n)])
        if not closed:
            for i in (0,count-1):
                for j in (range(n) if i else reversed(range(n))):
                    self.uv.append((.5+.48*cos(tau*j/n), .5+.48*sin(tau*j/n)))
                ids = list(range(start+i*n,start+(i+1)*n))
                self.faces.append(ids if i else ids[::-1])
                self.colors.append(color(min(i,count-2),0) if callable(color) else color)

    def tube(self, points, radii, color, n=8, width=(1,0,0)):
        path = list(map(Vector,points))
        rings = []
        for i,p in enumerate(path):
            t = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
            v = t.cross(Vector(width)).normalized()
            u = v.cross(t)
            r = radii[i] if isinstance(radii,list) else radii
            x,y = r if isinstance(r,tuple) else (r,r)
            rings.append([p+u*(x*cos(tau*j/n))+v*(y*sin(tau*j/n)) for j in range(n)])
        self.loft(rings,color)

    def axle(self, x, y, z, length, radius, color, n=10):
        self.tube([(x-length/2,y,z),(x+length/2,y,z)],radius,color,n,(0,1,0))

    def lathe(self, y, z, profile, color, n):
        # Profile winds clockwise in (axial, radial) coordinates.
        self.loft([[Vector((x,y+r*cos(tau*i/n),z-r*sin(tau*i/n))) for x,r in profile]
                   for i in range(n)],color,True)

    def emit(self, parent):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.vertices,[],self.faces)
        slots = sorted(set(self.colors))
        for i in slots:
            mesh.materials.append(materials[i])
        for f,c in zip(mesh.polygons,self.colors):
            f.material_index = slots.index(c)
        uv = mesh.uv_layers.new()
        for loop,xy in zip(uv.data,self.uv):
            loop.uv = xy
        mesh.update()
        ob = bpy.data.objects.new(self.name,mesh)
        bpy.context.scene.collection.objects.link(ob)
        ob.parent = parent
        ob.location = self.center/1000-parent.matrix_world.translation
        bpy.context.view_layer.update()
        return ob


def wheel(name,y):
    w = Part(name,(0,y,340))
    w.lathe(y,340,[(-12,314),(-15,326),(-10,337),(0,340),(10,337),(15,326),(12,314)],
            TIRE,64)
    def livery(i,j):
        if j in (0,2):
            if i in (1,33):
                return MINT
            if i%32 in (3,4,5):
                return WHITE
        return RIM
    w.lathe(y,340,[(-6,258),(-14,316),(14,316),(6,258)],livery,64)
    for i in range(14):
        a = tau*i/14
        side = (-1)**i
        w.tube([(side*24,y,340),(0,y+261*cos(a),340+261*sin(a))],(2,3),METAL,4)
    w.axle(0,y,340,110,10,METAL,8)
    w.axle(0,y,340,60,19,RIM,8)
    if y > 0:
        w.axle(-39,y,340,19,46,METAL,16)
        w.axle(-52,y,340,9,34,RIM,16)
    w.emit(root)


def chassis():
    f = Part('AeroFrame')
    bb = (0,0,270)
    f.tube([bb,(0,130,760),(0,143,805)],[(28,33),(20,28),(21,30)],PAINT)
    f.tube([(0,140,800),(0,174,934)],(14,26),RIM)
    f.tube([(0,135,778),(0,-305,814),(0,-427,826)],[(19,16),(19,21),(24,35)],PAINT)
    f.tube([(0,-455,708),(0,-414,870)],[(27,38),(23,30)],PAINT)
    f.tube([bb,(0,-90,369),(0,-293,585),(0,-322,616),(0,-335,630),(0,-347,643),
            (0,-445,745)],[(29,48),(23,43),(22,40),(22,40),(22,40),(22,40),(26,45)],
           lambda i,j: [PAINT,PAINT,WHITE,PAINT,WHITE,PAINT][i])
    f.axle(0,0,270,83,39,RIM)
    for s in (-1,1):
        hub = (s*53,410,340)
        f.tube([(s*18,0,270),(s*43,158,287),hub],[(13,24),(10,16),(8,12)],PAINT,6)
        f.tube([hub,(s*39,231,555),(s*10,110,696)],[11,10,16],PAINT,6)
        f.tube([(s*51,-590,340),(s*36,-492,656),(s*28,-465,702),(s*10,-452,715)],
               [(8,13),(11,26),(12,25),(14,21)],PAINT,6)
        f.tube([(s*16,97,940),(s*16,171,911),(s*16,248,949)],5,METAL,5)
    f.tube([(0,42,938),(0,95,942),(0,170,944),(0,237,947),(0,278,952),(0,290,954)],
           [(16,8),(24,14),(53,16),(75,17),(66,13),(49,8)],
           lambda i,j: MINT if i==4 else TIRE)
    f.tube([(0,-414,865),(0,-405,903)],21,RIM)
    # Upper and lower chain runs, tangent to the sprockets.
    for s in (-1,1):
        f.tube([(-52,0,270+s*96),(-52,410,340+s*34)],4,METAL,4)
    f.emit(root)


def cockpit():
    h = Part('Handlebar',(0,-405,900))
    h.tube([(0,-405,900),(0,-505,895)],[(23,19),(19,17)],RIM)
    h.axle(0,-505,895,316,16,RIM)
    for s in (-1,1):
        x = s*195
        h.tube([(s*145,-505,895),(s*184,-520,899),(x,-545,900)],16,RIM,6,(0,0,1))
        h.tube([(x,-540,900),(x,-571,900),(x,-611,880),
                (x,-625,838),(x,-602,793),(x,-557,775),(x,-486,764)],
               [16,17,17,16,16,16,16],lambda i,j: RIM if i<1 else TIRE,6)
        h.tube([(x,-558,898),(x,-590,925),(x,-618,936)],[18,23,15],RIM,6)
        h.tube([(x,-614,928),(x,-651,864),(x,-644,814)], [9,7,5],METAL,5)
        h.tube([(x,-493,765),(x,-481,763)],17,MINT,6)
    h.emit(root)


def drive():
    c = Part('Crankset',(0,0,270))
    c.lathe(0,270,[(-58,75),(-58,97),(-46,97),(-46,75)],lambda i,j: METAL if j==1 else RIM,24)
    for i in range(5):
        a = tau*i/5
        c.tube([(-52,0,270),(-52,82*cos(a),270+82*sin(a))],[(6,18),(6,10)],RIM,5)
    c.axle(0,0,270,150,20,METAL)
    for s in (-1,1):
        c.tube([(s*65,0,270),(s*73,0,270+s*170)],[(10,21),(8,15)],RIM,6)
    crank = c.emit(root)
    for s,name in [(1,'PedalLeft'),(-1,'PedalRight')]:
        z = 270+s*170
        p = Part(name,(s*105,0,z))
        p.axle(s*102,0,z,78,8,METAL,6)
        p.tube([(s*105,-36,z),(s*105,36,z)],(29,11),TIRE,8)
        p.emit(crank)


def build():
    global root, materials
    if bpy.app.background:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    else:
        # Live MCP resets the scene in a separate request before building.
        if bpy.data.objects:
            raise RuntimeError("Start with an empty scene")
    materials = [finish(*args) for args in FINISHES]
    root = bpy.data.objects.new('RoadBike',None)
    bpy.context.scene.collection.objects.link(root)
    wheel('FrontWheel',-590)
    wheel('RearWheel',410)
    chassis()
    cockpit()
    drive()
    print('Triangles',sum(len(m.loop_triangles) for m in bpy.data.meshes))
    out = ROOT/'art/exports/road_bike.glb'
    bpy.ops.export_scene.gltf(filepath=str(out), export_format='GLB', export_yup=True,
                              export_apply=True, export_materials='EXPORT', export_animations=False)
    shutil.copyfile(out,ROOT/'game/assets/models'/out.name)


if __name__ == '__main__':
    build()
