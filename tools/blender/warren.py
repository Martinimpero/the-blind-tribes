"""THE BURROW WARREN: a dense nest of small earth chambers joined by winding tunnels and crawl shortcuts, soft ground everywhere
(digging is cheap). See maplib.py for the conventions."""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from maplib import *

rooms = [
    ("nest", 7.0, 30.0, 3.8, "start"),
    ("burrow_nw", 18.0, 16.0, 3.0, "chamber"),
    ("burrow_sw", 18.0, 44.0, 3.0, "chamber"),
    ("mother_chamber", 30.0, 30.0, 4.4, "cavern"),
    ("larder_n", 30.0, 10.0, 2.8, "chamber"),
    ("larder_s", 30.0, 50.0, 2.8, "chamber"),
    ("burrow_ne", 42.0, 18.0, 3.2, "chamber"),
    ("burrow_se", 42.0, 42.0, 3.2, "chamber"),
    ("deep_den", 53.0, 30.0, 4.0, "den"),
    ("root_n", 52.0, 9.0, 2.6, "dead_end"),
    ("root_s", 52.0, 51.0, 2.6, "dead_end"),
]
# a, b, radius, winding waypoints between the two rooms (straight if none). Crawls (r 0.95) are the shortcuts.
legs = [
    (0, 1, 0.8, []),
    (1, 3, 1.8, [(24.0, 17.0), (24.5, 25.0)]),
    (2, 3, 1.8, [(24.0, 43.0), (24.5, 35.0)]),
    (3, 4, 1.8, [(33.5, 22.0), (28.5, 16.0)]),
    (3, 5, 1.8, [(33.5, 38.0), (28.5, 44.0)]),
    (3, 6, 1.8, [(36.0, 27.0), (38.0, 21.0)]),
    (3, 7, 1.8, [(36.0, 33.0), (38.0, 39.0)]),
    (6, 8, 1.8, [(47.0, 22.0), (49.5, 26.0)]),
    (7, 8, 1.8, [(47.0, 38.0), (49.5, 34.0)]),
    (4, 9, 1.8, [(40.0, 8.0), (46.0, 11.0)]),
    (5, 10, 1.8, [(40.0, 52.0), (46.0, 49.0)]),
    (1, 4, 1.8, [(23.0, 11.5)]),
    (2, 5, 1.8, [(23.0, 48.5)]),
    (3, 8, 1.8, []),
    (8, 9, 1.0, []),
    (8, 10, 1.0, []),
    (1, 2, 1.0, []),
    (6, 7, 1.0, []),
]
tunnels = [(a, b, r, True) for (a, b, r, w) in legs]
niches = [(14.6, 18.5, 11.5, 20.5), (14.6, 41.5, 11.5, 39.5), (27.0, 13.2, 24.5, 15.5), (27.0, 46.8, 24.5, 44.5),
          (45.2, 15.5, 47.5, 13.0), (45.2, 44.5, 47.5, 47.0), (56.8, 28.0, 59.5, 26.0), (56.8, 32.0, 59.5, 34.0),
          (30.0, 25.6, 30.0, 22.8), (30.0, 34.4, 30.0, 37.2), (48.5, 9.0, 45.5, 6.0), (48.5, 51.0, 45.5, 54.0)]

for i, (nm, x, z, r, kind) in enumerate(rooms):
    mat = "soft_rock" if i == 0 else ("sediment" if i in (4, 5, 9, 10) else "earth")
    cyl("air_" + nm, x, z, r, FLOOR, 6.4 if i == 3 else 5.8, "Air", mat, jitter=0.25, subdiv=2, seed=10 + i)
for k, (a, b, r, way) in enumerate(legs):
    pts = [(rooms[a][1], rooms[a][2])] + way + [(rooms[b][1], rooms[b][2])]
    tpath("air_tun_%d_%d" % (a, b), pts, r, "Air", "earth" if r > 1.0 else "sediment", jitter=0.18, seed=200 + k * 7)
for i, (x0, z0, x1, z1) in enumerate(niches):
    hcyl("air_niche_%d" % i, (x0, z0), (x1, z1), 0.8, "Air", "earth", segs=10, jitter=0.06, subdiv=0, seed=40 + i)
    marker("niche_%d" % i, x1, z1)
for i, rm in enumerate(rooms):
    marker("room_%d" % i, rm[1], rm[2], r=rm[3], kind=rm[4], label=rm[0])
for (a, b, r, w) in legs:
    marker("tunnel_%d_%d" % (a, b), 0, 0, a=a, b=b, r=r)

# the mother chamber: root-like soft rock columns; an old masonry wall stub buried in the den (the one hard thing in the warren)
for k in range(4):
    a = math.radians(70.0 + k * 90.0)
    cyl("root_%d" % k, 30.0 + math.cos(a) * 3.0, 30.0 + math.sin(a) * 3.0, 0.55, FLOOR - 0.5, 6.0, "Solid", "soft_rock", segs=10, jitter=0.18, subdiv=2, seed=60 + k)
box("old_wall_a", 56.0, 57.2, FLOOR - 0.5, FLOOR + 3.0, 26.5, 30.0, "Solid", "masonry", jitter=0.03, subdiv=2, seed=70)
box("old_wall_b", 56.0, 57.2, FLOOR - 0.5, FLOOR + 3.0, 31.5, 33.5, "Solid", "masonry", jitter=0.03, subdiv=2, seed=71)
for i, (x, z, r, h) in enumerate([(16.0, 18.5, 1.0, 0.7), (21.0, 43.0, 1.1, 0.7), (41.0, 20.5, 1.0, 0.6), (43.5, 40.0, 1.0, 0.6), (51.0, 8.0, 0.9, 0.6), (31.0, 51.5, 0.9, 0.6)]):
    sphere("mound_%d" % i, x, FLOOR + 0.05, z, r, h, r, "Solid", "earth", jitter=0.2, seed=130 + i)

pools = [(30.0, 10.0, 2.2), (30.0, 50.0, 2.2), (42.0, 18.0, 2.4), (42.0, 42.0, 2.4), (52.0, 9.0, 2.0), (52.0, 51.0, 2.0)]   # seeps: just deep enough in the middle to hide a hider

bake("warren", 120, 120, rooms, tunnels, niches, {
    "gates": [{"a": 8, "b": 9}, {"a": 8, "b": 10}, {"a": 1, "b": 2}, {"a": 6, "b": 7}],
    "rubble_rooms": [1, 2, 3, 4, 5, 6, 7, 9, 10],
    "keep_clear": [0, 8],
}, pools=pools)
