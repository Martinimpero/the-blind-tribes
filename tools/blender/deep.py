"""THE DEEP: ring of tall shafts around a great shaft, perches and ledges to climb to, skyways to glide between. Floors stay level
(navigation, spawns and the AI are floor based); everything vertical is above them. See maplib.py for the conventions."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maplib import *

TOP = 14.0
rooms = [
    ("nest", 6.0, 30.0, 3.8, "start"),
    ("shaft_nw", 20.0, 13.0, 4.5, "chamber"),
    ("shaft_sw", 20.0, 47.0, 4.5, "chamber"),
    ("great_shaft", 34.0, 30.0, 6.0, "cavern"),
    ("shaft_ne", 48.0, 13.0, 4.5, "chamber"),
    ("shaft_se", 48.0, 47.0, 4.5, "chamber"),
    ("well_n", 62.0, 22.0, 4.2, "chamber"),
    ("well_s", 62.0, 38.0, 4.2, "chamber"),
    ("sump_n", 34.0, 8.0, 3.6, "dead_end"),
    ("sump_s", 34.0, 52.0, 3.6, "dead_end"),
]
tunnels = [(0, 1, 0.8, True), (1, 3, 1.8, True), (2, 3, 1.8, True), (3, 4, 1.8, True), (3, 5, 1.8, True), (4, 6, 1.8, True),
           (5, 7, 1.8, True), (6, 7, 1.8, True), (1, 8, 1.8, True), (4, 8, 1.8, True), (2, 9, 1.8, True), (5, 9, 1.8, True),
           (1, 2, 1.0, True), (4, 5, 1.0, True)]
niches = [(15.8, 13.0, 12.5, 13.0), (15.8, 47.0, 12.5, 47.0), (52.2, 13.0, 55.5, 13.0), (52.2, 47.0, 55.5, 47.0),
          (34.0, 24.2, 34.0, 20.8), (34.0, 35.8, 34.0, 39.2), (62.0, 17.8, 62.0, 14.5), (62.0, 42.2, 62.0, 45.5)]
pools = [(29.5, 6.0, 2.8), (29.5, 54.0, 2.8), (62.0, 22.0, 3.0), (62.0, 38.0, 3.0)]      # lakes deeper than a hider's eyes in the middle

wall = {1: "soft_rock", 2: "soft_rock", 4: "soft_rock", 5: "soft_rock", 3: "hard_rock", 6: "hard_rock", 7: "hard_rock"}
for i, (nm, x, z, r, kind) in enumerate(rooms):
    if i == 0:
        cyl("air_nest", x, z, r, FLOOR, 5.5, "Air", "soft_rock", jitter=0.2, subdiv=1, seed=7)
    elif kind == "dead_end":
        cyl("air_" + nm, x, z, r, FLOOR, 6.0, "Air", "sediment", jitter=0.2, subdiv=3, seed=10 + i)
    else:
        top = TOP if i == 3 else TOP - 1.0
        ob = cyl("air_" + nm, x, z, r, FLOOR, top, "Air", wall[i], segs=24, jitter=0.22, subdiv=7, seed=10 + i)
        # strata: layers of sediment in the shaft wall, hard cap near the roof
        paint(ob, "sediment", lambda px, pz, py: 4.0 <= py <= 5.4 or 8.6 <= py <= 9.5)
        if i != 3:
            paint(ob, "hard_rock", lambda px, pz, py: py >= 11.5)
for name, (cx, cz) in (("air_pool_n", (29.5, 6.0)), ("air_pool_s", (29.5, 54.0))):
    cyl(name, cx, cz, 3.4, FLOOR, 3.8, "Air", "sediment", jitter=0.15, subdiv=1, seed=70)

for ai, bi, r, _ in tunnels:
    ra, rb = rooms[ai], rooms[bi]
    hcyl("air_tunnel_%d_%d" % (ai, bi), (ra[1], ra[2]), (rb[1], rb[2]), r, "Air", "sediment" if r > 1.0 else "soft_rock", jitter=0.12, seed=20 + ai * 3 + bi)
for i, (x0, z0, x1, z1) in enumerate(niches):
    hcyl("air_niche_%d" % i, (x0, z0), (x1, z1), 0.8, "Air", "soft_rock", segs=10, jitter=0.05, subdiv=0, seed=40 + i)
    marker("niche_%d" % i, x1, z1)
for i, rm in enumerate(rooms):
    marker("room_%d" % i, rm[1], rm[2], r=rm[3], kind=rm[4], label=rm[0])
for i, (ai, bi, r, _) in enumerate(tunnels):
    marker("tunnel_%d_%d" % (ai, bi), 0, 0, a=ai, b=bi, r=r)

# perches: pockets in the shaft wall (room, angle deg, height m, pocket radius), each with a stone ledge to land on
perches = [(1, 60, 6.5, 1.5), (1, 150, 9.0, 1.4), (1, 240, 11.5, 1.3), (2, -60, 6.5, 1.5), (2, 30, 9.0, 1.4), (2, 120, 11.5, 1.3),
           (4, 120, 6.5, 1.5), (4, 210, 9.0, 1.4), (4, 300, 11.5, 1.3), (5, 240, 6.5, 1.5), (5, 330, 9.0, 1.4), (5, 60, 11.5, 1.3),
           (6, 180, 7.0, 1.4), (6, 270, 10.0, 1.3), (7, 180, 7.0, 1.4), (7, 90, 10.0, 1.3)]
pts = {}
for k, (ri, ang, h, pr) in enumerate(perches):
    nm, x, z, r, _ = rooms[ri]
    a = math.radians(ang)
    px, pz = x + math.cos(a) * (r + 0.5), z + math.sin(a) * (r + 0.5)
    sphere("air_perch_%d" % k, px, FLOOR + h, pz, pr, pr * 0.85, pr, "Air", "soft_rock", jitter=0.12, seed=80 + k)
    cyl("ledge_%d" % k, x + math.cos(a) * (r - 0.7), z + math.sin(a) * (r - 0.7), 1.1, FLOOR + h - 0.9, FLOOR + h - 0.5, "Solid", "masonry", segs=10, jitter=0.02, subdiv=1, seed=90 + k)
    pts[k] = (px, pz, FLOOR + h)
# skyways: high tunnels joining perches of neighbouring shafts (a glide or a long walk along the roof of the world)
for a_, b_ in ((2, 3), (8, 9)):
    pa, pb = pts[a_], pts[b_]
    hcyl("air_sky_%d_%d" % (a_, b_), (pa[0], pa[1]), (pb[0], pb[1]), 1.0, "Air", "soft_rock", segs=10, jitter=0.1, subdiv=1, seed=100 + a_, y=(pa[2] + pb[2]) / 2.0)

# the great shaft: a spiral of ledges up the wall, to climb or to glide off
for k in range(7):
    a = math.radians(k * 55.0 + 20.0)
    cyl("spiral_%d" % k, 34.0 + math.cos(a) * 4.9, 30.0 + math.sin(a) * 4.9, 1.2, FLOOR + 3.0 + k * 1.5, FLOOR + 3.4 + k * 1.5, "Solid", "masonry", segs=10, jitter=0.02, subdiv=1, seed=110 + k)
# stalagmites to hide behind
for i, (x, z) in enumerate(((15.5, 17.5), (24.0, 43.0), (51.0, 10.5), (45.5, 50.0), (65.0, 36.0), (59.0, 24.5))):
    cyl("stalagmite_%d" % i, x, z, 0.7, FLOOR - 0.5, FLOOR + 3.2 + (i % 3), "Solid", "soft_rock", segs=10, jitter=0.12, subdiv=2, seed=120 + i)

bake("deep", 140, 120, rooms, tunnels, niches, {
    "gates": [{"a": 1, "b": 2}, {"a": 4, "b": 5}],
    "rubble_rooms": [1, 2, 4, 5, 6, 7, 8, 9],
    "keep_clear": [0, 3],
}, pools=pools)
