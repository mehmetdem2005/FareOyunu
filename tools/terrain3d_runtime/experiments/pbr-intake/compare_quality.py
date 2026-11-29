"""All mip levels measured independently; base data unmodified."""
import pathlib,sys,json
import numpy as np
root,out=map(pathlib.Path,sys.argv[1:])
result=[]
def vec(rgb):
    v=rgb/127.5-1
    return v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-9)
for f in sorted(out.glob("*.rgba8")):
    aid,kind,fmt=f.stem.split("__")
    raw=np.fromfile(root/aid/"mips"/(kind+".rgba8"),np.uint8)
    decoded=np.fromfile(f,np.uint8)
    assert raw.size==decoded.size==5592404
    off=0
    levels=[]
    for level in range(11):
        side=1024>>level; n=side*side*4
        a=raw[off:off+n].reshape(-1,4).astype(np.float64)
        b=decoded[off:off+n].reshape(-1,4).astype(np.float64)
        error=np.abs(a-b)
        rgb_rmse=float(np.sqrt(np.mean(error[:,:3]**2)))
        row={"level":level,"side":side,"rgb_rmse_8bit":rgb_rmse,"rgb_psnr_db":float(20*np.log10(255/rgb_rmse)) if rgb_rmse else None,"alpha_mae_8bit":float(error[:,3].mean()),"alpha_p95_8bit":float(np.percentile(error[:,3],95)),"alpha_max_8bit":float(error[:,3].max())}
        if kind=="normal_roughness":
            angle=np.degrees(np.arccos(np.clip(np.sum(vec(a[:,:3])*vec(b[:,:3]),axis=-1),-1,1)))
            row.update(normal_mean_deg=float(angle.mean()),normal_p95_deg=float(np.percentile(angle,95)),normal_max_deg=float(angle.max()))
        levels.append(row);off+=n
    assert off==raw.size
    result.append({"material":aid,"kind":kind,"format":fmt,"levels":levels})
    print("TF_QUALITY",aid,kind,fmt,json.dumps(levels[0]),flush=True)
assert len(result)>=8
assert {r["format"] for r in result}>={"etc2","astc4"}
assert sum(r["format"]=="etc2" for r in result)==4
assert sum(r["format"]=="astc4" for r in result)==4
(out/"quality.json").write_text(json.dumps(result,indent=2,allow_nan=False))
print("TF_QUALITY_MEASURED candidates=",len(result)," levels=",len(result)*11," rejected=",12-len(result))
