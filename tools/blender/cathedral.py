"""THE CATHEDRAL: authored in Blender geometry, baked into the game's terrain volume format.

Run headless (see tools/build_map.ps1):
    blender -b --python tools/blender/cathedral.py -- <project folder>

Convention (also documented in docs/MAPS.md), so any map can be authored by hand in Blender the same way:
  * collection "Air":    closed meshes whose INSIDE is open space (rooms, halls, tunnels, niches).
  * collection "Solid":  closed meshes whose inside is rock/masonry added back into the air (pillars, slabs, rubble, stairs).
  * each object has ONE material slot per surface type, named: earth, sediment, soft_rock, hard_rock, masonry.
    The material of a rock sample is that of the nearest surface, so a wall made of masonry stays masonry (undiggable) and a
    tunnel through it is soft rock (diggable).
  * empties in collection "Markers": room_N (custom prop r), tunnel_A_B (props a, b, r), niche_N.
  * floors are flat at y = 2.0 (the game's standing row); the volume is 32 cells (16 m) high.
The bake samples the signed distance of every grid sample (0.5 m) against the meshes (BVH nearest point; sign from the face
normal) and writes maps/<name>.btmap + the .blend source to art/maps/.
"""
import bpy, bmesh, sys, os, json, math, zlib, struct, random
from mathutils import Vector, bvhtree, noise, Matrix

PROJECT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
NAME = "cathedral"
CELL = 0.5
GW, GH, NY = 160, 110, 32          # cells; 80 m x 55 m x 16 m
FLOOR = 2.0
MATS = ["earth", "sediment", "soft_rock", "hard_rock", "masonry"]

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
coll = {n: bpy.data.collections.new(n) for n in ("Air", "Solid", "Markers")}
for c in coll.values():
    scene.collection.children.link(c)
mats = {}
for m in MATS:
    mats[m] = bpy.data.materials.new(m)

def mat_index(obj, name):
    for i, s in enumerate(obj.material_slots):
        if s.material and s.material.name == name:
            return i
    obj.data.materials.append(mats[name])
    return len(obj.material_slots) - 1

def finish(name, bm, kind, material, jitter=0.0, subdiv=0, seed=1):
    """bmesh -> object in collection `kind` with every face set to `material`."""
    if subdiv:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=subdiv, use_grid_fill=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if jitter > 0.0:
        bm.normal_update()
        for v in bm.verts:
            if v.co.z <= FLOOR + 0.06 and kind == "Air":
                continue                       # floors stay flat: the game walks on a single standing row
            n = noise.noise(Vector((v.co.x, v.co.y, v.co.z)) * 0.45 + Vector((seed * 7.1, 0, 0)))
            v.co += v.normal * (n * jitter)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    coll[kind].objects.link(ob)
    idx = mat_index(ob, material)
    for p in me.polygons:
        p.material_index = idx
    return ob

def box(name, x0, x1, y0, y1, z0, z1, kind, material, jitter=0.0, subdiv=0, seed=1):
    # NOTE: the game's horizontal axes are x and z; Blender's Z is up, so game (x, y, z) = Blender (x, z, y).
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((x0 + (x1 - x0) * (v.co.x + 0.5), z0 + (z1 - z0) * (v.co.y + 0.5), y0 + (y1 - y0) * (v.co.z + 0.5)))
    return finish(name, bm, kind, material, jitter, subdiv, seed)

def cyl(name, cx, cz, r, y0, y1, kind, material, segs=20, jitter=0.0, subdiv=0, seed=1):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=(y1 - y0))
    for v in bm.verts:
        v.co += Vector((cx, cz, (y0 + y1) / 2.0))
    return finish(name, bm, kind, material, jitter, subdiv, seed)

def hcyl(name, a, b, r, kind, material, segs=16, jitter=0.0, subdiv=1, seed=1):
    """Horizontal cylinder from game point a to b (x, z), its lowest point at the floor."""
    ax, az = a
    bx, bz = b
    length = math.hypot(bx - ax, bz - az)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=length)
    # cone axis is Blender Z: rotate it to lie along the segment (in the x-y plane of Blender), then move
    rot = Matrix.Rotation(math.pi / 2.0, 4, "Y")
    ang = math.atan2(bz - az, bx - ax)
    rot2 = Matrix.Rotation(ang, 4, "Z")
    for v in bm.verts:
        v.co = rot2 @ (rot @ v.co)
        v.co += Vector(((ax + bx) / 2.0, (az + bz) / 2.0, FLOOR + r))
    return finish(name, bm, kind, material, jitter, subdiv, seed)

def sphere(name, cx, cy, cz, rx, ry, rz, kind, material, jitter=0.0, seed=1):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=1.0)
    for v in bm.verts:
        v.co = Vector((cx + v.co.x * rx, cz + v.co.y * rz, cy + v.co.z * ry))
    return finish(name, bm, kind, material, jitter, 0, seed)

def marker(name, x, z, **props):
    e = bpy.data.objects.new(name, None)
    e.location = (x, z, FLOOR)
    for k, v in props.items():
        e[k] = v
    coll["Markers"].objects.link(e)

def paint(ob, material, test):
    """Set the material of the faces whose centre (game x, y, z) passes `test`."""
    idx = mat_index(ob, material)
    for p in ob.data.polygons:
        c = p.center
        if test(c.x, c.y, c.z):   # (game x, game z, game y)
            p.material_index = idx

# ---------------------------------------------------------------------------------------------------- the air
rooms = [  # name, x, z, r, kind
    ("nest", 6.0, 27.0, 3.8, "start"),
    ("crypt_west", 20.0, 12.0, 4.0, "chamber"),
    ("crypt_east", 20.0, 42.0, 4.0, "chamber"),
    ("nave_west", 33.0, 27.0, 5.0, "chamber"),
    ("crossing", 46.0, 27.0, 6.0, "cavern"),
    ("apse", 64.0, 27.0, 8.0, "cavern"),
    ("transept_n", 46.0, 11.0, 4.5, "chamber"),
    ("transept_s", 46.0, 43.0, 4.5, "chamber"),
    ("cloister", 72.0, 9.0, 4.5, "chamber"),
    ("ossuary", 72.0, 46.0, 4.5, "chamber"),
]
tunnels = [  # a, b, radius, (kind of connection: authored tunnel object or implicit through a hall)
    (0, 1, 0.8, True), (1, 3, 1.8, True), (2, 3, 1.8, True), (3, 4, 2.0, False), (4, 5, 2.0, False),
    (4, 6, 2.0, False), (4, 7, 2.0, False), (6, 8, 1.8, True), (7, 9, 1.8, True),
    (5, 8, 0.95, True), (5, 9, 0.95, True), (6, 1, 0.95, True), (7, 2, 0.95, True),
]
# the main hall: a box up to the springing of the vault, and the vault itself (an ellipse lying along the hall)
a = box("air_nave_floor", 26.0, 66.0, FLOOR, 9.0, 21.0, 33.0, "Air", "masonry", jitter=0.12, subdiv=13, seed=1)
nave_vault = sphere("air_nave_vault", 46.0, 9.0, 27.0, 21.0, 4.8, 6.0, "Air", "masonry", jitter=0.1, seed=2)
box("air_transept_n", 41.0, 51.0, FLOOR, 8.0, 6.0, 22.0, "Air", "masonry", jitter=0.12, subdiv=2, seed=3)
box("air_transept_s", 41.0, 51.0, FLOOR, 8.0, 32.0, 48.0, "Air", "masonry", jitter=0.12, subdiv=2, seed=4)
cyl("air_apse", 64.0, 27.0, 8.5, FLOOR, 11.0, "Air", "masonry", segs=28, jitter=0.15, subdiv=2, seed=5)
sphere("air_apse_dome", 64.0, 11.0, 27.0, 8.5, 3.5, 8.5, "Air", "masonry", jitter=0.1, seed=6)
cyl("air_nest", 6.0, 27.0, 3.8, FLOOR, 5.5, "Air", "soft_rock", jitter=0.2, subdiv=1, seed=7)
cyl("air_crypt_west", 20.0, 12.0, 4.0, FLOOR, 5.5, "Air", "sediment", jitter=0.2, subdiv=1, seed=8)
cyl("air_crypt_east", 20.0, 42.0, 4.0, FLOOR, 5.5, "Air", "sediment", jitter=0.2, subdiv=1, seed=9)
cyl("air_nave_west", 33.0, 27.0, 5.0, FLOOR, 8.0, "Air", "masonry", jitter=0.12, subdiv=1, seed=10)
box("air_cloister", 67.0, 78.0, FLOOR, 6.0, 4.0, 15.0, "Air", "soft_rock", jitter=0.25, subdiv=2, seed=11)
cyl("air_ossuary", 72.0, 46.0, 4.5, FLOOR, 5.5, "Air", "earth", jitter=0.25, subdiv=1, seed=12)
for i, (ai, bi, r, authored) in enumerate(tunnels):
    ra, rb = rooms[ai], rooms[bi]
    if authored:
        hcyl("air_tunnel_%d_%d" % (ai, bi), (ra[1], ra[2]), (rb[1], rb[2]), r, "Air", "soft_rock", jitter=0.12, seed=20 + i)
# niches: small pockets in the walls, the hiding places
niches = [(30.0, 20.0, 30.0, 17.2), (56.0, 20.0, 56.0, 17.2), (30.0, 34.0, 30.0, 36.8), (56.0, 34.0, 56.0, 36.8),
          (42.0, 6.0, 38.5, 6.0), (50.0, 48.0, 53.5, 48.0), (68.0, 56.0, 68.0, 52.8), (74.0, 4.0, 74.0, 1.6)]
for i, (x0, z0, x1, z1) in enumerate(niches):
    hcyl("air_niche_%d" % i, (x0, z0), (x1, z1), 0.6, "Air", "soft_rock", segs=10, jitter=0.05, subdiv=0, seed=40 + i)
    marker("niche_%d" % i, x1, z1)
for i, rm in enumerate(rooms):
    marker("room_%d" % i, rm[1], rm[2], r=rm[3], kind=rm[4], label=rm[0])
for i, (ai, bi, r, authored) in enumerate(tunnels):
    marker("tunnel_%d_%d" % (ai, bi), 0, 0, a=ai, b=bi, r=r)

# ---------------------------------------------------------------------------------------------------- the solid
for row, zc in enumerate((23.8, 30.2)):                  # the arcade: two rows of pillars
    for k in range(7):
        x = 30.0 + k * 5.3
        cyl("pillar_%d_%d" % (row, k), x, zc, 0.65, FLOOR - 0.5, 13.5, "Solid", "masonry", segs=14, jitter=0.04, subdiv=2, seed=60 + row * 8 + k)
for k in range(8):                                        # the apse ring
    ang = k * math.tau / 8.0 + 0.2
    cyl("apse_pillar_%d" % k, 64.0 + 5.2 * math.cos(ang), 27.0 + 5.2 * math.sin(ang), 0.55, FLOOR - 0.5, 11.0, "Solid", "masonry", segs=12, jitter=0.03, subdiv=2, seed=90 + k)
for side, (za, zb) in enumerate(((21.0, 23.2), (31.0, 33.0))):     # galleries: raised walkways along both aisles, one with a broken bay
    segs_x = [(36.0, 47.0), (50.0, 64.0)] if side == 0 else [(36.0, 58.0)]
    for j, (xa, xb) in enumerate(segs_x):
        box("gallery_%d_%d" % (side, j), xa, xb, 6.2, 7.0, za, zb, "Solid", "masonry", jitter=0.03, subdiv=2, seed=100 + side * 3 + j)
for i in range(20):                                       # the stair up to the north gallery: 20 steps of 0.25 m
    box("stair_%d" % i, 26.0 + 0.5 * i, 36.5, FLOOR - 0.2, FLOOR + 0.25 * (i + 1), 21.0, 23.2, "Solid", "masonry")
rubble = [(38.5, 26.0, 1.5, 0.9), (55.0, 25.0, 1.3, 0.8), (60.0, 31.0, 1.9, 1.1), (43.5, 30.5, 1.3, 0.8), (75.5, 11.5, 1.3, 0.8), (22.8, 44.2, 1.2, 0.7)]
for i, (x, z, r, hgt) in enumerate(rubble):               # collapsed masonry and soil: low mounds you can climb and hide in
    sphere("rubble_%d" % i, x, FLOOR + 0.05, z, r, hgt, r, "Solid", "earth", jitter=0.2, seed=120 + i)
# a fallen column lying across the nave
bm = bmesh.new()
bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=14, radius1=0.55, radius2=0.55, depth=5.0)
rot = Matrix.Rotation(math.pi / 2.0, 4, "Y")
for v in bm.verts:
    v.co = rot @ v.co
    v.co += Vector((51.5, 28.5, FLOOR + 0.5))
finish("fallen_column", bm, "Solid", "masonry", 0.03, 1, 130)
# collapsed bays: stretches of the north and south walls that are soil, not masonry: the places a hider can dig out
for ob in list(coll["Air"].objects):
    if ob.name == "air_nave_floor":
        paint(ob, "earth", lambda x, z, y: 34.0 <= x <= 39.0 and z < 22.0 and y > FLOOR + 0.3)
        paint(ob, "earth", lambda x, z, y: 27.0 <= x <= 31.0 and z > 32.0 and y > FLOOR + 0.3)
        paint(ob, "sediment", lambda x, z, y: 52.0 <= x <= 55.0 and z > 32.0 and y > FLOOR + 0.3)
    if ob.name == "air_apse":
        paint(ob, "hard_rock", lambda x, z, y: x > 70.5)
    if ob.name.startswith("air_transept"):
        paint(ob, "sediment", lambda x, z, y: y > FLOOR + 3.0)

# ---------------------------------------------------------------------------------------------------- bake
def build_bvh(ob):
    me = ob.data
    verts = [v.co.copy() for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    tree = bvhtree.BVHTree.FromPolygons(verts, polys, all_triangles=False)
    xs = [v.x for v in verts]; ys = [v.y for v in verts]; zs = [v.z for v in verts]
    return tree, (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))

def objects(kind):
    out = []
    for ob in coll[kind].objects:
        tree, lo, hi = build_bvh(ob)
        out.append((ob, tree, lo, hi))
    return out

air = objects("Air")
solid = objects("Solid")
MARGIN = 4.0
nx, ny, nz = GW, NY, GH
sx = nx + 1
sy = ny + 1
total = sx * sy * (nz + 1)
density = [4.0] * total
material = [2] * total                       # bedrock default: soft rock
best_abs = [99.0] * total                    # distance to the nearest surface seen so far (for the material pick)

_RAYS = [Vector((0.5774, 0.5773, 0.5775)).normalized(), Vector((-0.3, 0.8, 0.52)).normalized(), Vector((0.1, -0.35, 0.93)).normalized()]
def _inside(tree, p):
    """Majority vote of ray-crossing parity along three skew directions (a closed mesh: odd = inside)."""
    votes = 0
    for dirv in _RAYS:
        n = 0
        o = p.copy()
        for _ in range(64):
            loc, nrm, idx, dist = tree.ray_cast(o, dirv)
            if loc is None:
                break
            n += 1
            o = loc + dirv * 1e-4
        votes += n & 1
    return votes >= 2

def signed(ob, tree, lo, hi, p):
    """Signed distance of p to a closed mesh (negative inside), the material index at the nearest point, or None if far away."""
    if p.x < lo[0] - MARGIN or p.x > hi[0] + MARGIN or p.y < lo[1] - MARGIN or p.y > hi[1] + MARGIN or p.z < lo[2] - MARGIN or p.z > hi[2] + MARGIN:
        return None
    loc, nrm, index, dist = tree.find_nearest(p, MARGIN + 1.0)
    if loc is None:
        return None
    d = (p - loc).dot(nrm)
    if dist > 1e-6 and abs(d) < 0.2 * dist:
        sgn = -1.0 if _inside(tree, p) else 1.0           # nearest point is on an edge: the face normal cannot tell, count crossings
    else:
        sgn = -1.0 if d < 0.0 else 1.0
    return sgn * dist, ob.data.polygons[index].material_index if len(ob.data.polygons) > index else 0, ob

def mat_name(ob, i):
    return ob.material_slots[i].material.name if i < len(ob.material_slots) else "soft_rock"

# 1) air: density = min over air objects of the signed distance (negative inside = open), material from the nearest surface
for ob, tree, lo, hi in air:
    for z in range(nz + 1):
        pz = z * CELL
        if pz < lo[1] - MARGIN or pz > hi[1] + MARGIN:
            continue
        for y in range(ny + 1):
            py = y * CELL
            if py < lo[2] - MARGIN or py > hi[2] + MARGIN:
                continue
            for x in range(sx):
                px = x * CELL
                if px < lo[0] - MARGIN or px > hi[0] + MARGIN:
                    continue
                r = signed(ob, tree, lo, hi, Vector((px, pz, py)))   # Blender (x, y, z) = game (x, z, y)
                if r is None:
                    continue
                d, mi, o = r
                i = x + sx * (y + sy * z)
                if d < density[i]:
                    density[i] = max(d, -4.0)
                if abs(d) < best_abs[i]:
                    best_abs[i] = abs(d)
                    material[i] = MATS.index(mat_name(o, mi))
# 2) solids: added back into the air (density = max(density, -signed distance)), their material wins near their surface
for ob, tree, lo, hi in solid:
    for z in range(nz + 1):
        pz = z * CELL
        if pz < lo[1] - MARGIN or pz > hi[1] + MARGIN:
            continue
        for y in range(ny + 1):
            py = y * CELL
            if py < lo[2] - MARGIN or py > hi[2] + MARGIN:
                continue
            for x in range(sx):
                px = x * CELL
                if px < lo[0] - MARGIN or px > hi[0] + MARGIN:
                    continue
                r = signed(ob, tree, lo, hi, Vector((px, pz, py)))
                if r is None:
                    continue
                d, mi, o = r
                i = x + sx * (y + sy * z)
                inside_solid = -d                          # positive inside the solid body
                if inside_solid > density[i]:
                    density[i] = min(inside_solid, 4.0)
                if abs(d) < best_abs[i] + 0.0001 and inside_solid >= -0.25:
                    best_abs[i] = abs(d)
                    material[i] = MATS.index(mat_name(o, mi))
# the world shell stays solid
for z in range(nz + 1):
    for y in range(ny + 1):
        for x in range(sx):
            if x < 2 or z < 2 or x > nx - 2 or z > nz - 2 or y < 2 or y > ny - 2:
                i = x + sx * (y + sy * z)
                density[i] = 4.0

# the file: header (JSON) + zlib(int8 density, uint8 material)
q = bytearray(total)
for i, d in enumerate(density):
    q[i] = int(round(max(-4.0, min(4.0, d)) / 4.0 * 127.0)) & 0xFF
payload = zlib.compress(bytes(q) + bytes(material), 9)
meta = {
    "name": NAME, "format": 1, "cells": [nx, ny, nz], "voxel": CELL, "floor": FLOOR,
    "rooms": [{"pos": [rm[1], FLOOR, rm[2]], "r": rm[3], "floor": FLOOR, "kind": rm[4], "name": rm[0]} for rm in rooms],
    "tunnels": [{"a": a_, "b": b_, "r": r_} for (a_, b_, r_, _) in tunnels],
    "niches": [[n[2], FLOOR, n[3]] for n in niches],
    "variation": {
        # secret passages that a variant may seal (loops only: every room stays reachable without them)
        "gates": [{"a": 5, "b": 8}, {"a": 5, "b": 9}, {"a": 6, "b": 1}, {"a": 7, "b": 2}],
        # where loose rubble may be added (inside rooms, away from the doors): room index, how many mounds at most
        "rubble_rooms": [3, 4, 5, 6, 7, 8, 9],
        "keep_clear": [0, 1, 2],
    },
    "raw_bytes": total * 2,
}
hdr = json.dumps(meta).encode()
out_dir = os.path.join(PROJECT, "maps")
os.makedirs(out_dir, exist_ok=True)
with open(os.path.join(out_dir, NAME + ".btmap"), "wb") as f:
    f.write(b"BTM1")
    f.write(struct.pack("<I", len(hdr)))
    f.write(hdr)
    f.write(payload)
art = os.path.join(PROJECT, "art", "maps")
os.makedirs(art, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(art, NAME + ".blend"))
print("BAKED %s: %d samples, %d air, file %d bytes" % (NAME, total, sum(1 for d in density if d < 0.0), os.path.getsize(os.path.join(out_dir, NAME + ".btmap"))))
