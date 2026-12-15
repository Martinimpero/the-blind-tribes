"""Plan view of a baked map: python tools/map_plan.py <name> <level sample index> [out.png]  (air dark, rock by material colour)."""
import struct, zlib, json, sys
from PIL import Image
name, level = sys.argv[1], int(sys.argv[2])
out = sys.argv[3] if len(sys.argv) > 3 else "docs/img/%s_plan_%d.png" % (name, level)
b = open('maps/%s.btmap' % name, 'rb').read()
hl = struct.unpack('<I', b[4:8])[0]; meta = json.loads(b[8:8 + hl]); raw = zlib.decompress(b[8 + hl:])
nx, ny, nz = meta['cells']; sx, sy = nx + 1, ny + 1; n = sx * sy * (nz + 1)
d = [(v - 256 if v > 127 else v) / 127 * 4 for v in raw[:n]]; m = raw[n:2 * n]
col = {0: (224, 117, 43), 1: (245, 204, 56), 2: (82, 209, 97), 3: (128, 163, 242), 4: (209, 77, 242)}
sc = 6
im = Image.new('RGB', (nx * sc, nz * sc)); px = im.load()
for z in range(nz):
    for x in range(nx):
        i = x + sx * (level + sy * z)
        c = (20, 20, 24) if d[i] < 0 else tuple(int(v * 0.7) for v in col[m[i]])
        for a in range(sc):
            for bb in range(sc):
                px[x * sc + a, z * sc + bb] = c
im.save(out); print(out)
