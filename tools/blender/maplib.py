"""THE CATHEDRAL: authored in Blender geometry, baked into the game's terrain volume format.

Shared by every map script (tools/blender/<map>.py). Run headless through tools/build_map.ps1:
    blender -b --python tools/blender/<map>.py -- <project folder>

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
    """Vertical cylinder built from explicit rings (subdiv + 1 vertical bands) and triangle-fan caps: big n-gon caps subdivided by
    the grid-fill operator came out with holes in the floor."""
    bm = bmesh.new()
    rings = subdiv + 1
    ring_verts = []
    for k in range(rings + 1):
        zz = y0 + (y1 - y0) * k / rings
        ring_verts.append([bm.verts.new((cx + r * math.cos(math.tau * i / segs), cz + r * math.sin(math.tau * i / segs), zz)) for i in range(segs)])
    for k in range(rings):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((ring_verts[k][i], ring_verts[k][j], ring_verts[k + 1][j], ring_verts[k + 1][i]))
    for ring, top in ((ring_verts[0], False), (ring_verts[-1], True)):
        c = bm.verts.new((cx, cz, y1 if top else y0))
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((ring[j], ring[i], c) if top else (ring[i], ring[j], c))
    return finish(name, bm, kind, material, jitter, 0, seed)

def hcyl(name, a, b, r, kind, material, segs=16, jitter=0.0, subdiv=1, seed=1, y=None):
    """Horizontal cylinder from game point a to b (x, z), its lowest point at the floor (or centred at height y). Explicit rings
    with triangle-fan end caps (the grid-filled n-gon caps of the first version left holes under the rooms)."""
    ax, az = a
    bx, bz = b
    length = math.hypot(bx - ax, bz - az)
    ux, uz = (bx - ax) / length, (bz - az) / length
    px, pz = -uz, ux                                   # horizontal perpendicular
    cy = (FLOOR + r) if y is None else y
    rings = max(2, subdiv * 2 + 2)
    bm = bmesh.new()
    rv = []
    for k in range(rings + 1):
        t = k / rings
        cx, cz = ax + (bx - ax) * t, az + (bz - az) * t
        rv.append([bm.verts.new((cx + px * r * math.cos(math.tau * i / segs), cz + pz * r * math.cos(math.tau * i / segs), cy + r * math.sin(math.tau * i / segs))) for i in range(segs)])
    for k in range(rings):
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((rv[k][i], rv[k][j], rv[k + 1][j], rv[k + 1][i]))
    for ring, end in ((rv[0], (ax, az)), (rv[-1], (bx, bz))):
        c = bm.verts.new((end[0], end[1], cy))
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((ring[i], ring[j], c))
    return finish(name, bm, kind, material, jitter, 0, seed)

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


def tpath(name, pts, r, kind, material, jitter=0.12, seed=1, y=None):
    """A winding tunnel through the (x, z) points `pts`: one straight piece per leg and a ball at each bend."""
    for k in range(len(pts) - 1):
        hcyl("%s_%d" % (name, k), pts[k], pts[k + 1], r, kind, material, segs=12, jitter=jitter, subdiv=1, seed=seed + k, y=y)
    for k in range(1, len(pts) - 1):
        sphere("%s_b%d" % (name, k), pts[k][0], (FLOOR + r) if y is None else y, pts[k][1], r * 1.02, r, r * 1.02, kind, material, jitter=jitter * 0.5, seed=seed + 50 + k)


def bake(name, gw, gh, rooms, tunnels, niches, variation, pools=()):
    global NAME, GW, GH
    NAME, GW, GH = name, gw, gh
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
        "pools": [{"pos": [p[0], p[1]], "r": p[2]} for p in pools],
        "variation": variation,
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

