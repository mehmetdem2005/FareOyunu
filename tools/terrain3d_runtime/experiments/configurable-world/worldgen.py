"""Configurable deterministic Float32 tile reference, no project integration."""
import hashlib, math, json, os, pathlib, tempfile, shutil, numpy as np
def validate(c):
    w,h,sp,seed=c["width"],c["height"],c["spacing"],c["seed"]
    if type(w) is not int or type(h) is not int or not 2<=w<=8192 or not 2<=h<=8192 or w*h>16_777_216 or not math.isfinite(sp) or not .25<=sp<=4 or type(seed) is not int or not 0<=seed<2**32: raise ValueError("dimensions")
    if not isinstance(c["forms"],list) or len(c["forms"])>32: raise ValueError("forms")
    for f in c["forms"]:
        if f["kind"] not in ("hill","basin","plateau") or not all(math.isfinite(f[k]) for k in ("x","z","rx","rz","amplitude")) or min(f["rx"],f["rz"])<sp or abs(f["amplitude"])>1000: raise ValueError("form")
def tile(c,x0,z0,w,h):
    validate(c)
    if min(x0,z0)<0 or min(w,h)<1 or x0+w>c["width"] or z0+h>c["height"] or w*h>1_048_576: raise ValueError("tile")
    z,x=np.meshgrid(np.arange(z0,z0+h,dtype=np.float64)*c["spacing"],np.arange(x0,x0+w,dtype=np.float64)*c["spacing"],indexing="ij")
    out=np.zeros((h,w),np.float64)
    for f in c["forms"]:
        r=((x-f["x"])/f["rx"])**2+((z-f["z"])/f["rz"])**2
        k=np.exp(-r*r) if f["kind"]=="plateau" else np.exp(-r)
        out+=k*abs(f["amplitude"])*(-1 if f["kind"]=="basin" else 1)
    # World coordinate harmonics; no tile-local random state or seams.
    rng=np.random.default_rng(c["seed"])
    for period,amp in ((64,1.0),(16,.3),(4,.08)):
        a,b=rng.uniform(0,2*np.pi,2)
        out+=amp*np.sin(x*2*np.pi/period+a)*np.cos(z*2*np.pi/period+b)
    return out.astype("<f4")
def manifest(c):
    validate(c); digest=hashlib.sha256()
    for z in range(c["height"]):
        digest.update(tile(c,0,z,c["width"],1).tobytes())
    return {"width":c["width"],"height":c["height"],"spacing_m":c["spacing"],"format":"float32_le_meters","seed":c["seed"],"sha256":digest.hexdigest()}

def export_world(c,destination,rows=64):
    validate(c)
    if type(rows) is not int or rows<1 or rows*c["width"]>1_048_576: raise ValueError("rows")
    dst=pathlib.Path(destination)
    if dst.exists(): raise FileExistsError(dst)
    dst.parent.mkdir(parents=True,exist_ok=True)
    tmp=pathlib.Path(tempfile.mkdtemp(prefix=".terraforge-",dir=dst.parent))
    try:
        digest=hashlib.sha256(); lo=math.inf; hi=-math.inf
        with (tmp/"height.r32").open("wb") as out:
            for z in range(0,c["height"],rows):
                arr=tile(c,0,z,c["width"],min(rows,c["height"]-z))
                if not np.isfinite(arr).all(): raise ValueError("nonfinite")
                raw=arr.tobytes(); out.write(raw); digest.update(raw)
                lo=min(lo,float(arr.min())); hi=max(hi,float(arr.max()))
            out.flush(); os.fsync(out.fileno())
        m={"schema":1,"width":c["width"],"height":c["height"],"spacing_m":c["spacing"],"format":"float32_le_meters","sha256":digest.hexdigest(),"bytes":4*c["width"]*c["height"],"height_min_m":lo,"height_max_m":hi,"config":c}
        (tmp/"world.json").write_text(json.dumps(m,sort_keys=True,indent=2,allow_nan=False))
        if dst.exists(): raise FileExistsError(dst)
        tmp.rename(dst)
        return m
    finally:
        if tmp.exists(): shutil.rmtree(tmp)
