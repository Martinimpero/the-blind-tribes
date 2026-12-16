"""THE FLOODED CAVERNS: big domed halls with stalagmite pillars and four pool alcoves, ripples and splashes that mislead the ears.
See maplib.py for the conventions."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maplib import *

rooms = [
    ("nest", 7.0, 32.0, 3.8, "start"),
    ("hall_nw", 20.0, 16.0, 5.0, "cavern"),
    ("hall_sw", 20.0, 48.0, 5.0, "cavern"),
    ("great_hall", 36.0, 32.0, 6.0, "cavern"),
    ("hall_ne", 52.0, 16.0, 5.0, "cavern"),
    ("hall_se", 52.0, 48.0, 5.0, "cavern"),
    ("grotto_n", 36.0, 9.0, 3.4, "chamber"),
    ("grotto_s", 36.0, 55.0, 3.4, "chamber"),
    ("eastern_den", 58.0, 32.0, 3.6, "den"),
]
tunnels = [(0, 1, 0.8, True), (1, 3, 2.0, True), (2, 3, 2.0, True), (3, 4, 2.0, True), (3, 5, 2.0, True), (1, 6, 1.8, True),
           (4, 6, 1.8, True), (2, 7, 1.8, True), (5, 7, 1.8, True), (3, 8, 2.0, True), (4, 8, 1.8, True), (5, 8, 1.8, True),
           (1, 2, 1.0, True), (4, 5, 1.0, True)]
def _niche(ri, ang, length=3.2):
    nm, x, z, r, _ = rooms[ri]
    d = math.radians(ang)
    return (x + math.cos(d) * (r - 0.6), z + math.sin(d) * (r - 0.6), x + math.cos(d) * (r + length), z + math.sin(d) * (r + length))
niches = [_niche(1, 200), _niche(2, 160), _niche(4, -20), _niche(5, 20), _niche(3, 90), _niche(3, 270), _niche(6, 180), _niche(7, 180)]
alcoves = [(15.5, 10.5), (15.5, 53.5), (56.5, 10.5), (56.5, 53.5)]
pools = [(a[0], a[1], 2.8) for a in alcoves] + [(21.0, 17.5, 3.6), (21.0, 46.5, 3.6), (51.0, 17.5, 3.6), (51.0, 46.5, 3.6)]   # four alcove pools and four hall lakes

for i, (nm, x, z, r, kind) in enumerate(rooms):
    if i == 0:
        cyl("air_nest", x, z, r, FLOOR, 5.5, "Air", "soft_rock", jitter=0.2, subdiv=1, seed=7)
    elif kind == "cavern":
        h = 8.5 if i == 3 else 7.0
        ob = cyl("air_" + nm, x, z, r, FLOOR, h, "Air", "soft_rock", segs=26, jitter=0.25, subdiv=5, seed=10 + i)
        paint(ob, "sediment", lambda px, pz, py: 3.5 <= py <= 4.6)
        paint(ob, "hard_rock", lambda px, pz, py: py <= FLOOR + 1.0)
        sphere("air_%s_dome" % nm, x, FLOOR + h, z, r, 2.2, r, "Air", "soft_rock", jitter=0.2, seed=30 + i)
    else:
        cyl("air_" + nm, x, z, r, FLOOR, 5.0, "Air", "sediment", jitter=0.2, subdiv=2, seed=10 + i)
for k, (cx, cz) in enumerate(alcoves):
    cyl("air_alcove_%d" % k, cx, cz, 3.5, FLOOR, 3.8, "Air", "sediment", jitter=0.15, subdiv=1, seed=60 + k)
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

# stalagmite columns, floor to dome, three or four per hall, kept off the room centre and the marker spots
for i, (nm, x, z, r, kind) in enumerate(rooms):
    if kind != "cavern":
        continue
    for k, ang in enumerate((70.0, 220.0, 300.0) if i != 3 else (60.0, 120.0, 200.0, 250.0, 300.0)):
        a = math.radians(ang)
        cyl("column_%d_%d" % (i, k), x + math.cos(a) * r * 0.68, z + math.sin(a) * r * 0.68, 0.8, FLOOR - 0.5, 8.5 if i == 3 else 7.0, "Solid", "masonry", segs=12, jitter=0.05, subdiv=3, seed=80 + i * 5 + k)
for i, (x, z, r, h) in enumerate([(16.0, 20.0, 1.2, 0.7), (45.0, 40.0, 1.3, 0.8), (58.0, 44.0, 1.1, 0.6), (30.0, 12.0, 1.0, 0.6)]):
    sphere("rock_%d" % i, x, FLOOR + 0.05, z, r, h, r, "Solid", "hard_rock", jitter=0.2, seed=140 + i)

bake("flooded", 130, 130, rooms, tunnels, niches, {
    "gates": [{"a": 1, "b": 2}, {"a": 4, "b": 5}],
    "rubble_rooms": [1, 2, 3, 4, 5, 6, 7],
    "keep_clear": [0, 3],
}, pools=pools)
