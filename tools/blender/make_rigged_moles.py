# Rigged, animated creature models for THE BLIND TRIBES (blockout art: same species for hider and hunter, one shared skeleton and one
# shared animation set). Run:  blender -b -P tools/blender/make_rigged_moles.py -- <output folder>
# Faces +Y (forward), Z up, feet at z = 0. Each primitive is bound 100% to one bone (rigid parts, which suits a stylised blockout),
# the parts are joined into one skinned mesh, and the animations are exported as glTF animations named "<name>-loop" (Godot loops
# those on import) or "<name>" (one shot).
import bpy, bmesh, math, sys, os, random
from mathutils import Vector

out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(out_dir, exist_ok=True)
random.seed(7)

def reset():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)

def mat(name, rgb, rough=0.8, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (rgb[0], rgb[1], rgb[2], 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m

def add(obj, m, smooth=True):
    obj.data.materials.append(m)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj

def sphere(name, loc, scale, m, seg=24, rings=16, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    return add(o, m)

def cone(name, loc, radius, depth, m, rot=(0, 0, 0), verts=10):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=radius, radius2=0.0, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.transform_apply(rotation=True)
    return add(o, m)

def cyl(name, loc, radius, depth, m, rot=(0, 0, 0), verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.transform_apply(rotation=True)
    return add(o, m)

def box(name, loc, size, m, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    return add(o, m, smooth=False)


BONES = {   # name: (parent, head position)
    "root": (None, (0, 0, 0.0)),
    "body": ("root", (0, 0, 0.42)),
    "head": ("body", (0, 0.42, 0.38)),
    "armL": ("body", (-0.30, 0.30, 0.34)), "armR": ("body", (0.30, 0.30, 0.34)),
    "legL": ("body", (-0.22, -0.30, 0.25)), "legR": ("body", (0.22, -0.30, 0.25)),
    "wingL": ("body", (-0.27, 0.05, 0.60)), "wingR": ("body", (0.27, 0.05, 0.60)),
    "tail": ("body", (0, -0.55, 0.30)),
}

def bind(o, bone):
    vg = o.vertex_groups.new(name=bone)
    vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
    return o

def build_parts(name, skin_rgb, claw_rgb, ridge, snout):
    skin = mat(name + "_skin", skin_rgb, 0.85)
    claw = mat(name + "_claw", claw_rgb, 0.5)
    wing = mat(name + "_wing", [c * 0.7 for c in skin_rgb], 0.9)
    pink = mat(name + "_nose", (0.62, 0.38, 0.36), 0.6)
    P = []
    def put(o, bone):
        o.scale = (1, 1, 1)
        P.append(bind(o, bone))
    put(sphere("body", (0, 0, 0.42), (0.34, 0.55, 0.30), skin), "body")
    put(sphere("head", (0, 0.58, 0.38), (0.20, 0.28, 0.17), skin), "head")
    put(cone("snout", (0, 0.58 + 0.28 + snout * 0.25, 0.36), 0.085, snout, pink, rot=(-math.pi / 2, 0, 0), verts=14), "head")
    for i, a in enumerate((-0.5, 0.0, 0.5)):
        for side in (-1, 1):
            put(cyl("whisker", (side * 0.07, 0.95 + snout * 0.15, 0.36 + a * 0.05), 0.006, 0.22, pink,
                    rot=(0, math.pi / 2 + a * 0.4, side * 0.35 * (1 + abs(a))), verts=5), "head")
    for side in (-1, 1):
        s = "L" if side < 0 else "R"
        put(sphere("shoulder", (side * 0.30, 0.30, 0.34), (0.15, 0.20, 0.18), skin), "arm" + s)
        put(sphere("paw", (side * 0.40, 0.55, 0.20), (0.17, 0.20, 0.07), skin), "arm" + s)
        for dx in (-0.09, 0.0, 0.09):
            put(cone("claw", (side * 0.40 + dx, 0.76, 0.17), 0.028, 0.22, claw, rot=(-math.pi / 2, 0, 0), verts=8), "arm" + s)
        put(sphere("hind", (side * 0.22, -0.34, 0.14), (0.11, 0.17, 0.12), skin), "leg" + s)
        put(sphere("hindpaw", (side * 0.22, -0.20, 0.05), (0.09, 0.13, 0.04), skin), "leg" + s)
        bpy.ops.mesh.primitive_cube_add(location=(side * 0.27, -0.05, 0.60), rotation=(0, side * 0.55, side * 0.18))
        w = bpy.context.active_object
        w.name = "wing"
        w.scale = (0.012, 0.36, 0.17)
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        put(add(w, wing), "wing" + s)
    put(cone("tail", (0, -0.70, 0.30), 0.06, 0.28, skin, rot=(math.pi / 2, 0, 0), verts=10), "tail")
    if ridge:
        for i in range(7):
            put(cone("spike", (0, 0.35 - i * 0.14, 0.70 + 0.04 * (3 - abs(3 - i))), 0.045, 0.17, claw, verts=6), "body")
    return P

def build_armature():
    arm_data = bpy.data.armatures.new("rig")
    arm = bpy.data.objects.new("rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = {}
    for n, (par, head) in BONES.items():
        b = arm_data.edit_bones.new(n)
        b.head = Vector(head)
        b.tail = Vector(head) + Vector((0, 0.12, 0))     # every bone points along +Y with no roll: local axes = world axes
        b.roll = 0.0
        eb[n] = b
    for n, (par, head) in BONES.items():
        if par:
            eb[n].parent = eb[par]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm

# ---------------------------------------------------------------- animations
def key_cycle(t0, t1, v0, v1, t):
    return v0 + (v1 - v0) * max(0.0, min(1.0, (t - t0) / (t1 - t0)))

def A(rot=None, loc=None):
    return {"rot": rot or {}, "loc": loc or {}}

def walk_like(t, amp, bob, pitch, crawl=0.0):
    s = math.sin(2 * math.pi * t)
    r = {"armL": (0.45 * amp * s, 0, 0), "armR": (-0.45 * amp * s, 0, 0),
         "legL": (-0.5 * amp * s, 0, 0), "legR": (0.5 * amp * s, 0, 0),
         "body": (pitch, 0, 0.07 * amp * s), "head": (-pitch * 0.6, 0, -0.10 * amp * s),
         "tail": (0, 0, 0.35 * amp * s)}
    l = {"body": (0, 0, bob * math.cos(4 * math.pi * t) - crawl)}
    return A(r, l)

def anim_idle(t):
    s = math.sin(2 * math.pi * t)
    return A({"head": (0.05 * math.sin(2 * math.pi * t + 1), 0.03 * s, 0), "tail": (0, 0, 0.10 * s), "wingL": (0, 0.03 * s, 0), "wingR": (0, -0.03 * s, 0),
              "armL": (0.03 * s, 0, 0), "armR": (-0.03 * s, 0, 0)}, {"body": (0, 0, 0.010 * s)})

def anim_walk(t): return walk_like(t, 1.0, 0.020, 0.0)
def anim_run(t): return walk_like(t, 1.7, 0.050, -0.14)
def anim_crawl(t): return walk_like(t, 0.7, 0.008, 0.10, crawl=0.15)

def anim_dig(t):
    a = math.sin(2 * math.pi * t)
    return A({"armL": (0.9 * a - 0.35, 0.0, 0.25), "armR": (-0.9 * a - 0.35, 0.0, -0.25), "body": (-0.25, 0.05 * a, 0), "head": (-0.3, 0, 0),
              "legL": (0.3 * a, 0, 0), "legR": (-0.3 * a, 0, 0), "tail": (0, 0, 0.2 * a)}, {"body": (0, 0.03 * abs(a), -0.07)})

def anim_climb(t):
    a = math.sin(2 * math.pi * t)
    return A({"armL": (-1.35 + 0.5 * a, 0, 0.2), "armR": (-1.35 - 0.5 * a, 0, -0.2), "legL": (-0.5 * a - 0.3, 0, 0), "legR": (0.5 * a - 0.3, 0, 0),
              "body": (0.55, 0, 0.05 * a), "head": (-0.3, 0, 0), "tail": (0.2, 0, 0.15 * a)}, {"body": (0, 0, 0.02 * abs(a))})

def anim_cling(t):
    s = math.sin(2 * math.pi * t)
    return A({"armL": (-1.45, 0, 0.55), "armR": (-1.45, 0, -0.55), "legL": (-0.5, 0, 0.45), "legR": (-0.5, 0, -0.45),
              "body": (0.9 + 0.02 * s, 0, 0), "head": (-0.45, 0, 0), "tail": (0.4, 0, 0.1 * s)}, {})

def anim_glide(t):
    s = math.sin(2 * math.pi * t)
    return A({"wingL": (0, -1.35 + 0.05 * s, 0), "wingR": (0, 1.35 - 0.05 * s, 0), "armL": (-0.3, 0, 1.0), "armR": (-0.3, 0, -1.0),
              "legL": (0.5, 0, 0.35), "legR": (0.5, 0, -0.35), "body": (-0.10, 0, 0.03 * s), "head": (0.1, 0, 0), "tail": (0.3, 0, 0.08 * s)}, {})

def anim_fall(t):
    s = math.sin(2 * math.pi * t)
    return A({"wingL": (0, -0.8 + 0.12 * s, 0), "wingR": (0, 0.8 - 0.12 * s, 0), "armL": (-0.9, 0, 0.8 + 0.1 * s), "armR": (-0.9, 0, -0.8 - 0.1 * s),
              "legL": (0.6, 0, 0.4), "legR": (0.6, 0, -0.4), "body": (0.15, 0, 0), "head": (-0.2, 0, 0), "tail": (0.5, 0, 0.2 * s)}, {})

def anim_strike(t):      # wind-up, lunge, recover
    w = key_cycle(0.0, 0.35, 0.0, 1.0, t) if t < 0.35 else key_cycle(0.60, 1.0, 1.0, 0.0, t) if t > 0.6 else 1.0
    th = key_cycle(0.35, 0.55, 0.0, 1.0, t) if 0.35 <= t < 0.6 else (1.0 if t >= 0.6 and t <= 0.6 else 0.0)
    if t >= 0.6:
        th = key_cycle(0.6, 1.0, 1.0, 0.0, t)
        w = 0.0
    elif t >= 0.35:
        w = key_cycle(0.35, 0.5, 1.0, 0.0, t)
    return A({"armL": (0.8 * w - 1.1 * th, 0, 0.15 * th), "armR": (0.8 * w - 1.1 * th, 0, -0.15 * th), "body": (0.2 * w - 0.25 * th, 0, 0), "head": (-0.15 * th, 0, 0),
              "legL": (-0.3 * th, 0, 0), "legR": (-0.3 * th, 0, 0)}, {"body": (0, -0.08 * w + 0.28 * th, -0.03 * th)})

def anim_hit(t):         # recoil and recover
    k = math.sin(math.pi * min(1.0, t * 1.15)) if t < 0.87 else 0.0
    return A({"body": (0.35 * k, 0, 0.12 * k), "head": (0.4 * k, 0, 0), "armL": (-0.5 * k, 0, 0.6 * k), "armR": (-0.5 * k, 0, -0.6 * k), "tail": (0.4 * k, 0, 0)},
             {"body": (0, -0.15 * k, 0)})

ANIMS = [("idle", 48, True, anim_idle), ("walk", 24, True, anim_walk), ("run", 16, True, anim_run), ("crawl", 28, True, anim_crawl),
         ("dig", 18, True, anim_dig), ("climb", 26, True, anim_climb), ("cling", 40, True, anim_cling), ("glide", 36, True, anim_glide),
         ("fall", 20, True, anim_fall), ("strike", 16, False, anim_strike), ("hit", 14, False, anim_hit)]

def make_animations(arm):
    arm.animation_data_create()
    ad = arm.animation_data
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
    for name, n, loop, fn in ANIMS:
        act = bpy.data.actions.new(name + ("-loop" if loop else ""))
        act.use_fake_user = True
        ad.action = act
        for f in range(n + 1):
            t = f / n
            pose = fn(t if loop else min(t, 0.999) if f < n else 1.0)
            for pb in arm.pose.bones:
                r = pose["rot"].get(pb.name, (0, 0, 0))
                l = pose["loc"].get(pb.name, (0, 0, 0))
                pb.rotation_euler = r
                pb.location = l
                pb.keyframe_insert("rotation_euler", frame=f + 1)
                pb.keyframe_insert("location", frame=f + 1)
        tr = ad.nla_tracks.new()
        tr.name = act.name
        st = tr.strips.new(act.name, 1, act)
        ad.action = None
    for pb in arm.pose.bones:
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)

def mole(name, skin_rgb, claw_rgb, ridge=False, snout=0.45):
    parts = build_parts(name, skin_rgb, claw_rgb, ridge, snout)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    mesh = bpy.context.active_object
    mesh.name = name
    bpy.ops.object.shade_smooth()
    arm = build_armature()
    mesh.parent = arm
    mod = mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    make_animations(arm)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True)
    print("exported", path, "verts", len(mesh.data.vertices), "anims", [a.name for a in bpy.data.actions])

reset(); mole("tribe_mole", (0.36, 0.30, 0.27), (0.85, 0.80, 0.70))
for a in list(bpy.data.actions): bpy.data.actions.remove(a)
reset(); mole("hunter_mole", (0.20, 0.17, 0.17), (0.90, 0.88, 0.80), ridge=True, snout=0.7)
