# Art-direction prototype models for THE BLIND TRIBES (blockout, not final art).
# Run:  blender -b -P tools/blender/make_prototype_models.py -- <output folder>
# Builds, from primitives: the tribe creature (mole-like: heavy digging forelimbs, smooth eyeless head with a sensory snout and
# whiskers, vestigial wing membranes on the back), the hunter (larger, ridged back, longer snout, bone claws), a ruined arch with
# a broken pillar, and a rock formation. Each is exported as a binary glTF with simple materials.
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

def join_export(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.shade_smooth()
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True)
    print("exported", path, "verts", len(o.data.vertices))

def mole(name, scale, skin_rgb, claw_rgb, ridge=False, snout=0.45):
    """Faces +Y (forward), Z up, feet at z = 0. Roughly 1.1 m long at scale 1."""
    skin = mat(name + "_skin", skin_rgb, 0.85)
    claw = mat(name + "_claw", claw_rgb, 0.5)
    wing = mat(name + "_wing", [c * 0.7 for c in skin_rgb], 0.9)
    pink = mat(name + "_nose", (0.62, 0.38, 0.36), 0.6)
    parts = []
    parts.append(sphere("body", (0, 0, 0.42), (0.34, 0.55, 0.30), skin))
    parts.append(sphere("head", (0, 0.58, 0.38), (0.20, 0.28, 0.17), skin))
    parts.append(cone("snout", (0, 0.58 + 0.28 + snout * 0.25, 0.36), 0.085, snout, pink, rot=(-math.pi / 2, 0, 0), verts=14))
    for i, a in enumerate((-0.5, 0.0, 0.5)):                       # whiskers: thin sensory hairs instead of eyes
        for side in (-1, 1):
            parts.append(cyl("whisker", (side * 0.07, 0.95 + snout * 0.15, 0.36 + a * 0.05), 0.006, 0.22, pink,
                             rot=(0, math.pi / 2 + a * 0.4, side * 0.35 * (1 + abs(a))), verts=5))
    for side in (-1, 1):
        # heavy digging forelimbs: a broad shoulder, a big flat paw and three long claws
        parts.append(sphere("shoulder", (side * 0.30, 0.30, 0.34), (0.15, 0.20, 0.18), skin))
        parts.append(sphere("paw", (side * 0.40, 0.55, 0.20), (0.17, 0.20, 0.07), skin))
        for k, dx in enumerate((-0.09, 0.0, 0.09)):
            parts.append(cone("claw", (side * 0.40 + dx, 0.76, 0.17), 0.028, 0.22, claw, rot=(-math.pi / 2, 0, 0), verts=8))
        parts.append(sphere("hind", (side * 0.22, -0.34, 0.14), (0.11, 0.17, 0.12), skin))
        parts.append(sphere("hindpaw", (side * 0.22, -0.20, 0.05), (0.09, 0.13, 0.04), skin))
        # vestigial wing membrane: a thin folded wedge lying along the flank
        bpy.ops.mesh.primitive_cube_add(location=(side * 0.27, -0.05, 0.60), rotation=(0, side * 0.55, side * 0.18))
        w = bpy.context.active_object
        w.name = "wing"
        w.scale = (0.012, 0.36, 0.17)
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        parts.append(add(w, wing))
    parts.append(cone("tail", (0, -0.70, 0.30), 0.06, 0.28, skin, rot=(math.pi / 2, 0, 0), verts=10))
    if ridge:
        for i in range(7):                                         # hunter: a ridge of bone spikes down the back
            parts.append(cone("spike", (0, 0.35 - i * 0.14, 0.70 + 0.04 * (3 - abs(3 - i))), 0.045, 0.17, claw, verts=6))
    for p in parts:
        p.scale = (1, 1, 1)
    join_export(parts, name)
    bpy.context.active_object.scale = (scale, scale, scale)

def ruin():
    stone = mat("ruin_stone", (0.46, 0.45, 0.50), 0.9)
    dark = mat("ruin_dark", (0.30, 0.30, 0.34), 0.95)
    parts = []
    for side in (-1, 1):                                           # two pillars of stacked drums, slightly shifted and chipped
        x = side * 1.5
        parts.append(box("base", (x, 0, 0.18), (0.62, 0.62, 0.18), dark))
        for i in range(5):
            r = 0.40 - 0.01 * i
            o = cyl("drum", (x + random.uniform(-0.025, 0.025), random.uniform(-0.025, 0.025), 0.42 + i * 0.52), r, 0.50, stone,
                    rot=(0, 0, random.uniform(0, 1)), verts=14)
            parts.append(o)
        parts.append(box("cap", (x, 0, 3.12), (0.55, 0.55, 0.12), dark))
    # the arch: wedge blocks along a half circle between the pillar caps
    n = 9
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        c = (1.5 * -math.cos(a), 0, 3.24 + 1.5 * math.sin(a))
        parts.append(box("voussoir", c, (0.30, 0.38, 0.30), stone if i != 4 else dark, rot=(0, -(math.pi / 2 - a), 0)))
    parts.append(box("fallen", (0.2, 1.4, 0.22), (0.45, 0.45, 0.22), dark, rot=(0, 0.1, 0.6)))   # fallen block
    parts.append(box("fallen2", (-0.9, 1.0, 0.12), (0.30, 0.30, 0.12), stone, rot=(0.2, 0, 1.0)))
    join_export(parts, "ruin_arch")

def rock():
    m = mat("rock", (0.40, 0.33, 0.27), 0.95)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=1.0, location=(0, 0, 0.8))
    o = bpy.context.active_object
    o.scale = (1.4, 1.0, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    tex = bpy.data.textures.new("rockn", "CLOUDS")
    tex.noise_scale = 0.9
    d = o.modifiers.new("d", "DISPLACE")
    d.texture = tex
    d.strength = 0.6
    bpy.ops.object.modifier_apply(modifier="d")
    add(o, m)
    join_export([o], "rock_a")

reset(); mole("tribe_mole", 1.0, (0.36, 0.30, 0.27), (0.85, 0.80, 0.70))
reset(); mole("hunter_mole", 1.0, (0.20, 0.17, 0.17), (0.90, 0.88, 0.80), ridge=True, snout=0.7)
reset(); ruin()
reset(); rock()
