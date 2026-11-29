"""Crop exact Float32 bytes for native bake size tests; not the new generator."""
import sys,pathlib,json,hashlib,shutil,numpy as np
src,dst=map(pathlib.Path,sys.argv[1:3]); side=int(sys.argv[3])
assert side in (512,1024)
m=json.loads((src/"world.json").read_text())
a=np.memmap(src/"height.r32",dtype="<f4",mode="r",shape=(4096,4096))
tile=np.ascontiguousarray(a[:side,:side]);raw=tile.tobytes()
(dst/"height.r32").write_bytes(raw)
for name in ("soil","rock","sand","grass"):shutil.copyfile(src/(name+".png"),dst/(name+".png"))
m.update(samples=side,regions=(side//512)**2,extent_m=(side-1)*.25,sha256=hashlib.sha256(raw).hexdigest(),height_min_m=float(tile.min()),height_max_m=float(tile.max()),spawn_m=[side*.125,side*.125])
(dst/"world.json").write_text(json.dumps(m))
