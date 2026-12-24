"""Blender 5.3.1. Run with --python art/blender/build_athlete.py -- --preview.
FK, .L on +X. Joint coordinates below in mm, scene in metres. -Y faces
forward (+Z in glTF, so rotate the instance about Y for a -Z course).
"""
import bpy
import random
import shutil
import sys
from math import sin, cos, tau
from pathlib import Path
from mathutils import Quaternion, Vector

ROOT = Path(__file__).resolve().parents[2]
RED, WHITE, SKIN, CAP, HELMET, SHOE, INK, GLASS, LIP = range(9)
PALETTE = [
    ('TriSuit_Primary', 'FF573D', .8), ('TriSuit_Accent', 'FFFDF5', .8),
    ('Skin', 'B86340', .62), ('SwimCap', 'FF573D', .48),
    ('AeroHelmet', 'FF573D', .35), ('Shoes', 'F0F5EB', .55),
    ('Carbon', '13243B', .69), ('Polarized', '09728A', .19),
    ('Umber', '42212A', .7),
]


def material(name, color, rough):
    mat = bpy.data.materials.new(name)
    rgb = tuple(int(color[i:i+2], 16)/255 for i in (0, 2, 4))
    linear = tuple(c/12.92 if c <= .04045 else ((c+.055)/1.055)**2.4 for c in rgb) + (1,)
    mat.diffuse_color = linear
    shader = next(n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for key, value in [('Base Color', linear), ('Roughness', rough), ('Metallic', 0.)]:
        shader.inputs[key].default_value = value
    return mat


def skeleton():
    rig = bpy.data.objects.new('ARM_Athlete', bpy.data.armatures.new('Athlete'))
    collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')

    def bone(name, a, b, parent=None):
        eb = rig.data.edit_bones.new(name)
        eb.head, eb.tail = Vector(a)/1000, Vector(b)/1000
        if parent:
            eb.parent = rig.data.edit_bones[parent]
            eb.use_connect = (eb.head-eb.parent.tail).length < .00001

    bone('Root', (0,0,0), (0,0,160))
    bone('Hips', (0,0,948), (0,0,1080), 'Root')
    bone('Spine', (0,0,1080), (0,0,1290), 'Hips')
    bone('Chest', (0,0,1290), (0,0,1510), 'Spine')
    bone('Neck', (0,0,1510), (0,-14,1610), 'Chest')
    bone('Head', (0,-14,1610), (0,-14,1820), 'Neck')
    for s, side in [(1,'.L'), (-1,'.R')]:
        shoulder, elbow, wrist = (207*s,0,1450), (346*s,0,1170), (440*s,-45,933)
        hip, knee, ankle = (96*s,0,948), (102*s,-24,527), (108*s,0,102)
        bone('Shoulder'+side, (0,0,1480), shoulder, 'Chest')
        bone('UpperArm'+side, shoulder, elbow, 'Shoulder'+side)
        bone('Forearm'+side, elbow, wrist, 'UpperArm'+side)
        bone('Hand'+side, wrist, (479*s,-77,775), 'Forearm'+side)
        bone('Thigh'+side, hip, knee, 'Hips')
        bone('Shin'+side, knee, ankle, 'Thigh'+side)
        bone('Foot'+side, ankle, (108*s,-180,38), 'Shin'+side)
    bpy.ops.object.mode_set(mode='OBJECT')
    return rig


def blend(a, b, fraction):
    return {a: 1-fraction, b: fraction}


class Surface:
    def __init__(self):
        self.points, self.weights, self.faces, self.seams = [], [], [], set()

    def loft(self, n, rows, bind, warp=None, paint=None):
        """Stack elliptical sections (z, x, y, half width, depth, material above).
        Split the rear meridian and end discs for UV unwrapping.
        """
        rings = []
        for j, (z,x,y,w,d,mat) in enumerate(rows):
            ring = []
            for i in range(n):
                a = tau*i/n
                p = (x-w*sin(a), y+d*cos(a), z)
                if warp:
                    p = warp(j, *p)
                ring.append(len(self.points))
                self.points.append(Vector(p)/1000)
                self.weights.append(bind(j) if callable(bind) else {bind: 1})
            if rings:
                prev = rings[-1]
                self.seams.add((prev[0], ring[0]))
                for i in range(n):
                    k = (i+1)%n
                    m = rows[j-1][-1]
                    self.faces.append(((prev[i],prev[k],ring[k],ring[i]),
                                       paint(j-1,i,m) if paint else m))
            rings.append(ring)
        for ring, mat in [(rings[0][::-1], rows[0][-1]), (rings[-1], mat)]:
            for i,v in enumerate(ring):
                self.seams.add(tuple(sorted((v,ring[i-1]))))
            self.faces.append((ring, mat))

    def oval(self, bone, m, x,y,z,w,d,h,n=10):
        self.loft(n, [(z+h*t,x,y,w*r,d*r,m) for t,r in
                      [(-.96,.28),(-.61,.8),(0,1),(.61,.8),(.96,.28)]], bone)

    def finish(self, name, rig):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], [f for f,m in self.faces])
        assert not mesh.validate()
        obj = bpy.data.objects.new(name,mesh)
        collection.objects.link(obj)
        slots = sorted(set(m for f,m in self.faces))
        for m in slots:
            mesh.materials.append(materials[m])
        for poly, (_,m) in zip(mesh.polygons,self.faces):
            poly.material_index = slots.index(m)
        for e in mesh.edges:
            e.use_seam = e.key in self.seams
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.unwrap(method='ANGLE_BASED', margin=.002)
        bpy.ops.object.mode_set(mode='OBJECT')
        obj.select_set(False)
        for i, weights in enumerate(self.weights):
            assert abs(sum(weights.values())-1)<1e-6 and len(weights)<=4
            for key,w in weights.items():
                if w:
                    group = obj.vertex_groups.get(key) or obj.vertex_groups.new(name=key)
                    group.add([i],w,'REPLACE')
        obj.parent = rig
        obj.modifiers.new('Skinning','ARMATURE').object = rig
        return obj


def torso(b):
    def bind(j):
        if j < 5:
            return blend('Hips','Spine',[0,0,0,.15,.6][j])
        return blend('Spine','Chest',[.04,.24,.47,.61,.78,.94,1,1,1,1,1][j-5])

    slope = [0,0,0,0,0,.13,.42,.65,.65,.65,.41,.16,0,0,0,0]
    def sash(j,x,y,z):
        # Follow the taper of the waist as the stripe descends around the flank.
        dz = slope[j]*x
        return x*(1+dz*.00098), y*(1+dz*.00085), z+dz

    b.loft(24, [
        (872,0,8,87,66,INK),(902,0,9,151,99,INK),(965,0,10,179,122,INK),
        (1025,0,5,169,115,RED),(1085,0,0,150,99,RED),(1145,0,0,143,97,RED),
        (1200,0,0,154,105,RED),(1250,0,-2,168,114,WHITE),
        (1262,0,-3,171,116,RED),(1276,0,-3,174,119,WHITE),
        (1368,0,-5,195,132,RED),(1422,0,-4,209,124,RED),
        (1460,0,0,213,107,RED),(1498,0,0,174,85,RED),
        (1526,0,0,85,75,INK),(1531,0,0,73,68,INK)],
        bind, sash)
    b.loft(14, [(1480,0,0,81,73,SKIN),(1540,0,-3,66,61,SKIN),
                (1590,0,-13,63,60,SKIN),(1650,0,-14,77,73,SKIN)],
           lambda j: blend('Chest','Neck',[0,.7,1,1][j]))


def limbs(b,s,side):
    def limb(rows, chain, n):
        b.loft(n, [(z,s*x,y,w,d,m) for z,x,y,w,d,m,k,t in rows],
               lambda j: blend(chain[rows[j][6]],chain[rows[j][6]+1],rows[j][7]))

    limb([
        (774,477,-82,12,24,SKIN,0,0),(790,482,-82,23,40,SKIN,0,0),
        (835,478,-77,29,49,SKIN,0,0),(881,463,-63,31,49,SKIN,0,0),
        (922,445,-48,27,34,SKIN,0,.25),(944,436,-43,28,34,SKIN,0,.8),
        (978,423,-35,32,39,SKIN,0,1),(1058,393,-17,48,53,SKIN,0,1),
        (1107,373,-7,51,55,SKIN,0,1),(1144,357,-1,44,48,SKIN,1,.08),
        (1170,346,0,46,49,SKIN,1,.5),(1196,334,0,48,50,SKIN,1,.92),
        (1232,316,-4,52,59,SKIN,1,1),(1290,288,-5,65,73,SKIN,1,1),
        (1334,265,-2,65,70,WHITE,1,1),(1348,258,-1,66,71,INK,1,1),
        (1357,253,0,68,72,RED,1,1),(1407,229,0,78,84,RED,2,.06),
        (1450,205,0,84,87,RED,2,.26),(1488,195,0,67,70,RED,2,.51),
        (1510,185,0,43,45,RED,2,.75),(1516,181,0,20,24,RED,2,.86)],
        [a+side for a in ('Hand','Forearm','UpperArm','Shoulder')],14)
    if side == '.L':
        b.loft(14, [(953,432,-41,32,39,INK),(958,430,-40,34,41,INK),
                    (985,420,-34,37,44,INK),(989,419,-33,35,42,INK)],'Forearm.L')
        b.oval('Forearm.L',GLASS,426,-77,972,15,6,12,12)
    b.oval('Hand'+side,SKIN,s*448,-110,854,19,22,45)
    limb([
        (57,108,0,35,37,WHITE,0,0),(101,108,0,37,43,WHITE,0,.48),
        (142,108,0,34,41,RED,0,.93),(153,108,0,35,42,WHITE,0,1),
        (167,108,0,36,43,SKIN,0,1),(214,107,6,36,44,SKIN,0,1),
        (313,106,12,55,65,SKIN,0,1),(384,105,3,66,76,SKIN,0,1),
        (432,104,-7,62,66,SKIN,0,1),(486,103,-20,53,56,SKIN,1,.05),
        (510,102,-24,55,60,SKIN,1,.26),(527,102,-26,57,63,SKIN,1,.5),
        (549,102,-24,59,63,SKIN,1,.79),(587,101,-19,67,71,SKIN,1,1),
        (647,101,-15,80,86,INK,1,1),(660,101,-14,82,88,WHITE,1,1),
        (680,101,-13,84,91,RED,1,1),(706,101,-12,87,94,INK,1,1),
        (788,99,-6,98,107,INK,1,1),(874,96,1,100,114,INK,2,.04),
        (937,93,6,96,116,INK,2,.24),(980,89,9,85,103,INK,2,.61),
        (1012,85,10,61,81,INK,2,.95)],
        ['Foot'+side,'Shin'+side,'Thigh'+side,'Hips'],16)
    b.loft(16, [(0,s*108,-66,56,128,INK),(10,s*108,-68,65,141,SHOE),
                (31,s*108,-68,67,144,RED),(38,s*108,-68,66,144,SHOE),
                (57,s*108,-68,63,139,SHOE),(69,s*108,-58,60,125,SHOE),
                (80,s*108,-27,55,91,SHOE),(109,s*108,-3,49,65,INK),
                (116,s*108,0,44,56,INK)],'Foot'+side,
           paint=lambda j,i,m: RED if j in (4,5,6) and min(i,15-i)==j-2 else m)


def head(b):
    b.loft(20, [
        (1571,0,-80,36,36,SKIN),(1581,0,-63,54,63,SKIN),
        (1607,0,-39,76,90,SKIN),(1651,0,-24,92,103,SKIN),
        (1680,0,-20,96,107,SKIN),(1714,0,-20,96,110,SKIN),
        (1752,0,-16,94,105,SKIN),(1794,0,-13,75,84,SKIN),
        (1816,0,-10,46,53,SKIN)], 'Head')
    # Cropped hair with a high forehead and lowered nape.
    def hair(j,x,y,z):
        return x,y,z-(y+15)*[.66,.57,.41,.16,0,0][j]
    b.loft(20, [(1679,0,-12,97,108,LIP),(1702,0,-12,99,111,LIP),
                (1740,0,-12,100,114,LIP),(1786,0,-12,91,103,LIP),
                (1817,0,-12,65,77,LIP),(1830,0,-12,32,43,LIP)],'Head',hair)
    b.loft(8,[(1636,0,-129,13,10,SKIN),(1648,0,-133,18,22,SKIN),
              (1686,0,-118,10,14,SKIN)],'Head')
    b.oval('Head',LIP,0,-128,1616,25,3,3)
    for s in (-1,1):
        b.oval('Head',SKIN,95*s,-21,1662,17,22,33,12)
        b.oval('Head',INK,89*s,-64,1691,10,51,7)
        # Swept wraparound lenses with dark brow bar.
        b.loft(16,[(1661,s*43,-127,23,10,INK),(1666,s*43,-127,32,13,GLASS),
                   (1693,s*46,-125,45,16,INK),(1704,s*45,-123,46,16,INK)],
               'Head',lambda j,x,y,z:(x,y+.006*x*x,z+.09*abs(x)))
    b.oval('Head',INK,0,-133,1695,18,8,8)


def gear(helmet):
    b = Surface()
    m = HELMET if helmet else CAP
    # Angle the white stripe across both sides of the shell.
    def shape(j,x,y,z):
        factor = [1,.92,.75,.63,.36,.12,0,0][j]
        return x,y,z+factor*(-.42*(y+15)) + [0,0,.18,.18,.09,0,0,0][j]*x
    rows = [(1690,0,-10,105,122,INK),(1707,0,-10,108,124,m),
            (1742,0,-10,110,126,WHITE),(1770,0,-10,108,124,m),
            (1803,0,-10,95,112,m),(1827,0,-10,74,90,m),
            (1840,0,-10,47,59,m),(1845,0,-10,22,28,m)]
    if helmet:
        rows = [(z+10+5*i,x,y+18,w+14,d+39,mat)
                for i,(z,x,y,w,d,mat) in enumerate(rows)]
    def vents(j,i,mat):
        if helmet and j in (4,5,6) and i in (1,4,9,11,14,16,21,24):
            return INK
        return mat
    b.loft(26,rows,'Head',shape,vents)
    return b


def build():
    global collection, materials
    if bpy.app.background:
        bpy.ops.wm.read_factory_settings(use_empty=True)
    else:
        # Keep the running MCP add-on and its event loop alive.
        for data in (bpy.data.objects, bpy.data.collections, bpy.data.meshes,
                     bpy.data.armatures, bpy.data.materials, bpy.data.actions):
            for item in list(data):
                data.remove(item, do_unlink=True)
    random.seed(17)
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.render.fps = 30
    collection = bpy.data.collections.new('COL_Athlete')
    scene.collection.children.link(collection)
    materials = [material(*row) for row in PALETTE]
    rig = skeleton()
    body = Surface()
    torso(body)
    for s,side in [(1,'.L'),(-1,'.R')]:
        limbs(body,s,side)
    head(body)
    body.finish('AthleteMesh',rig)
    gear(False).finish('SwimCapMesh',rig)
    gear(True).finish('AeroHelmetMesh',rig)
    print('Triangles:', sum(len(mesh.loop_triangles) for mesh in bpy.data.meshes))
    return rig


# Durations in 30 fps intervals. Include the closing sample on every strip.
CLIPS = dict(SwimStroke=30, BikePedal=20, RunSprint=15, TransitionAction=54, Celebrate=45)
DOWN = Vector((0, 0, -1))


def pitch(angle):
    return Quaternion((1, 0, 0), angle)


def stride(phase):
    # Periodic Catmull-Rom ankle path (forward, height, toe-down pitch).
    keys = [( .24,.295,.18), (.245,.148,.08), (0,.102,0), (-.235,.183,.46),
            (-.39,.31,1.03), (-.39,.481,1.24), (-.18,.535,1.02), (.055,.45,.57)]
    index = phase * len(keys)
    t = index % 1
    a,b,c,d = [Vector(keys[(int(index)+i) % len(keys)]) for i in (-1,0,1,2)]
    return b + .5*t*((c-a)+t*((2*a-5*b+4*c-d)+t*(3*(b-c)+d-a)))


def bake_pose(rig, clip, phase, frame, previous):
    angle = tau*phase
    wave = sin(angle)
    swim, bike, run, change = [clip == k for k in ('SwimStroke','BikePedal','RunSprint','TransitionAction')]
    bones = rig.pose.bones
    rotations = {'Root': Quaternion()}
    heads = {'Root': Vector()}

    def joint(name):
        bone = bones[name].bone
        parent = bone.parent.name
        return heads[parent] + rotations[parent] @ (bone.head_local-bone.parent.head_local)

    def set_bone(name, rotation, position=None):
        # Absolute rest-to-pose rotations keep the baked IK independent of bone roll.
        pb = bones[name]
        parent = pb.parent.name
        rest = pb.bone.matrix_local.to_quaternion()
        local = rest.inverted() @ rotations[parent].inverted() @ rotation @ rest
        if name in previous:
            local.make_compatible(previous[name])
        previous[name] = local
        pb.rotation_quaternion = local
        pb.keyframe_insert('rotation_quaternion', frame=frame)
        if position is not None:
            pb.location = rest.inverted() @ (position-pb.bone.head_local)
            pb.keyframe_insert('location', frame=frame)
        heads[name] = joint(name) if position is None else position
        rotations[name] = rotation

    def aim(name, direction):
        bone = bones[name].bone
        return (bone.tail_local-bone.head_local).rotation_difference(Vector(direction))

    def reach(first, second, target, pole):
        delta = target-joint(first)
        a, b = bones[first].length, bones[second].length
        distance = min(delta.length, a+b-.0001)
        axis = delta.normalized()
        along = (distance**2+a*a-b*b)/(2*distance)
        normal = (pole-axis*axis.dot(pole)).normalized()
        proximal = axis*along + normal*(a*a-along*along)**.5
        set_bone(first, aim(first, proximal))
        set_bone(second, aim(second, axis*distance-proximal))

    if swim:
        hips = Vector((0,0,.012*cos(2*angle)))
        pelvis, back, chest, gaze = 1.55,1.58,1.59,1.25
    elif bike:
        # Pelvis clears the .960 m saddle by the depth of the shorts.
        hips = Vector((0,.170,1.043))
        pelvis, back, chest, gaze = .62,1.13,1.22+.012*cos(2*angle),.24
    elif run:
        hips = Vector((.012*wave,0,.949+.043*cos(2*angle)))
        pelvis, back, chest, gaze = .09,.18,.17,.04
    elif change:
        dip = (.5-.5*cos(3*angle))**2
        hips = Vector((.037*wave, .07*dip,.93-.16*dip))
        pelvis, back, chest, gaze = .12+.55*dip,.24+.64*dip,.3+.66*dip,.15+.55*dip
    else:
        lift = min(phase*3,1)
        lift = lift*lift*(3-2*lift)
        hips = Vector((0,0,.928-.08*sin(tau*lift/2)+.015*lift*sin(3*angle)))
        pelvis, back, chest, gaze = 0,-.07*lift,-.14*lift,-.32*lift

    roll = .32*wave if swim else .105*cos(angle) if run else 0
    set_bone('Hips', pitch(pelvis), hips)
    set_bone('Spine', pitch(back) @ Quaternion((0,0,1),roll*.45))
    torso_rot = pitch(chest) @ Quaternion((0,0,1),roll)
    set_bone('Chest', torso_rot)
    set_bone('Neck', pitch((chest+gaze)/2))
    set_bone('Head', pitch(gaze))

    for sign, suffix in [(1,'.L'),(-1,'.R')]:
        shoulder, upper, fore, hand, thigh, shin, foot = [
            part+suffix for part in ('Shoulder','UpperArm','Forearm','Hand','Thigh','Shin','Foot')]
        p = (phase + (.5 if sign < 0 else 0)) % 1
        t = p*tau
        drive = cos(t)
        set_bone(shoulder, torso_rot)
        if bike:
            # Shared origin and positive X crank rotation from build_road_bike.py.
            pedal = Vector((.105*sign,-.170*sin(t),.270+.170*drive))
            ankle = pedal + Vector((0,.105,.113))
            foot_pitch = 0
            grip = Vector((.195*sign,-.590,.925))
            palm = Vector((-.015*sign,-.072,-.049))
            reach(upper,fore,grip-palm,Vector((.32*sign,.9,-1)))
            set_bone(hand,aim(hand,palm))
        else:
            spread = .08*sign
            if run:
                forward, height, foot_pitch = stride(p)
                ankle = Vector((.095*sign,-forward,height))
                swing = cos(t-.29)
                arm = .28+.79*swing
                elbow = 1.53-.1*swing
            elif swim:
                # Pull below the water and recover elbow-first above the surface.
                kick = .21*sin(3*t)
                set_bone(thigh,pitch(tau/4+kick) @ aim(thigh,DOWN))
                set_bone(shin,pitch(tau/4+kick+.13+.12*cos(3*t)) @ aim(shin,DOWN))
                foot_pitch = 2.87
                arm = t-tau/4+.25*sin(t)
                elbow = .13+.85*sin(t)**2
                spread = sign*(.14+.65*max(0,-sin(t))**2)
            elif change:
                ankle = Vector((sign*.155,sign*.11,.102))
                foot_pitch = 0
                arm = -.28+.65*sin(3*angle+.6*sign)
                elbow = 1.63-.71*dip+.18*drive
                spread = .26*sign
            else:
                ankle = Vector((.17*sign,0,.102))
                foot_pitch = 0
                arm = -.28-lift*(2.58+.09*sin(3*angle))
                elbow = 1.29-lift*.93
                spread = sign*(.16+.44*lift)

            def swing_rotation(name, bend):
                return pitch(bend) @ Quaternion((0,1,0),-spread) @ aim(name,DOWN)
            set_bone(upper,swing_rotation(upper,arm))
            set_bone(fore,swing_rotation(fore,arm-elbow))
            set_bone(hand,swing_rotation(hand,arm-elbow+.13))
        if not swim:
            reach(thigh,shin,ankle,Vector((.065*sign,-1,0)))
        set_bone(foot,pitch(foot_pitch))


def animate(rig):
    data = rig.animation_data_create()
    for clip, duration in CLIPS.items():
        action = bpy.data.actions.new(clip)
        data.action = action
        previous = {}
        for i in range(duration+1):
            bake_pose(rig,clip,i/duration,i+1,previous)
        data.action = None
        track = data.nla_tracks.new()
        track.name = clip
        strip = track.strips.new(clip,1,action)
        strip.extrapolation = 'NOTHING'
        track.mute = True
    bpy.context.scene.frame_set(1)


def export():
    path = ROOT/'art/exports/athlete_rig.glb'
    mirror = ROOT/'game/assets/models'/path.name
    for dest in (path, mirror):
        dest.parent.mkdir(exist_ok=True, parents=True)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB',
        export_animation_mode="NLA_TRACKS", export_anim_slide_to_zero=True,
        export_apply=False, export_animations=True, export_yup=True,
        export_skins=True, export_materials='EXPORT', export_texcoords=True)
    shutil.copyfile(path,mirror)


def preview(rig):
    # Freeze evaluated skin in four views, showing discipline-specific kit.
    scene = bpy.context.scene
    originals = [o for o in scene.objects if o.type == 'MESH']
    for o in originals:
        o.hide_render = True
    shots = [('Celebrate',36,None,-2.12,0), ('RunSprint',1,None,-.88,0),
             ('BikePedal',1,'AeroHelmetMesh',.22,0), ('SwimStroke',9,'SwimCapMesh',1.76,1)]
    for i,(clip,frame,kit,x,z) in enumerate(shots):
        for track in rig.animation_data.nla_tracks:
            track.mute = track.name != clip
        scene.frame_set(frame)
        deps = bpy.context.evaluated_depsgraph_get()
        for src in originals:
            if src.name in ('AthleteMesh', kit):
                mesh = bpy.data.meshes.new_from_object(src.evaluated_get(deps))
                copy = bpy.data.objects.new('Preview', mesh)
                collection.objects.link(copy)
                copy.location = (x,0,z)
                copy.rotation_euler.z = -i*tau/4
    bpy.ops.object.camera_add(location=(0,-7,1.04),rotation=(tau/4,0,0))
    scene.camera = cam = bpy.context.object
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = 5.96
    scene.world = bpy.data.worlds.new('Studio')
    scene.world.color = (.45,.54,.68)
    bpy.ops.mesh.primitive_plane_add(size=200)
    bpy.context.object.data.materials.append(material('Ground','AABCCA',1))
    for pos,power,size in [((-3,-4,5),440,4),((4,-2,3),160,3),((1,2,4),370,3)]:
        bpy.ops.object.light_add(type='AREA',location=pos)
        light = bpy.context.object
        light.rotation_euler = (Vector((0,0,1))-light.location).to_track_quat('-Z','Y').to_euler()
        light.data.energy = power
        light.data.size = size
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 2086, 840
    scene.render.resolution_percentage = 100
    scene.render.filepath = str(ROOT/'art/previews/athlete_rig.png')
    bpy.ops.render.render(write_still=True)


if __name__ == '__main__':
    rig = build()
    animate(rig)
    export()
    if '--preview' in sys.argv:
        preview(rig)
