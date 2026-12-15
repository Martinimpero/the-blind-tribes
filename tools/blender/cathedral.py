"""THE CATHEDRAL (see maplib.py for the conventions). Run through tools/build_map.ps1."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maplib import *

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
    (5, 8, 1.0, True), (5, 9, 1.0, True), (6, 1, 1.0, True), (7, 2, 1.0, True),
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
    hcyl("air_niche_%d" % i, (x0, z0), (x1, z1), 0.8, "Air", "soft_rock", segs=10, jitter=0.05, subdiv=0, seed=40 + i)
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


bake("cathedral", 160, 110, rooms, tunnels, niches, {
    # secret passages that a variant may seal (loops only: every room stays reachable without them)
    "gates": [{"a": 5, "b": 8}, {"a": 5, "b": 9}, {"a": 6, "b": 1}, {"a": 7, "b": 2}],
    # where loose rubble may be added (inside rooms, away from the doors)
    "rubble_rooms": [3, 4, 5, 6, 7, 8, 9],
    "keep_clear": [0, 1, 2],
})
