"""Packed texture mip chains, exact base level, linear color filtering.
Normals decode as signed vectors, then renormalize each filtered vector.
Height and roughness scalar channels are averaged independently.
"""
import hashlib,json,pathlib
import numpy as np
from PIL import Image

def srgb_decode(v): return np.where(v<=.04045,v/12.92,((v+.055)/1.055)**2.4)
def srgb_encode(v): return np.where(v<=.0031308,12.92*v,1.055*np.maximum(v,0)**(1/2.4)-.055)
def mean2(a):
    h,w,c=a.shape
    return a.reshape(h//2,2,w//2,2,c).mean(axis=(1,3))
def u8(a): return np.floor(np.clip(a,0,1)*255+.5).astype(np.uint8)
def chain(base,kind):
    if base.shape!=(1024,1024,4) or base.dtype!=np.uint8 or kind not in ("albedo_height","normal_roughness"): raise ValueError("mip input")
    levels=[base.copy()]
    f=base.astype(np.float64)/255.
    if kind=="albedo_height": f[:,:,:3]=srgb_decode(f[:,:,:3])
    else: f[:,:,:3]=2*f[:,:,:3]-1
    while f.shape[0]>1:
        f=mean2(f)
        out=f.copy()
        if kind=="albedo_height": out[:,:,:3]=srgb_encode(out[:,:,:3])
        else:
            v=out[:,:,:3]; norm=np.linalg.norm(v,axis=2,keepdims=True)
            out[:,:,:3]=np.where(norm>1e-8,v/np.maximum(norm,1e-8),np.array([0.,0.,1.]))*.5+.5
        levels.append(u8(out))
    return levels

def generate(packed,output):
    packed=pathlib.Path(packed); output=pathlib.Path(output)
    output.mkdir(parents=True,exist_ok=False)
    meta={}
    for kind in ("albedo_height","normal_roughness"):
        with Image.open(packed/(kind+".png")) as im:
            if im.mode!="RGBA": raise ValueError("packed mode")
            base=np.asarray(im,dtype=np.uint8)
        levels=chain(base,kind); raw=b"".join(a.tobytes() for a in levels)
        path=output/(kind+".rgba8");path.write_bytes(raw)
        offset=0; desc=[]
        for a in levels:
            data=a.tobytes();desc.append({"width":a.shape[1],"height":a.shape[0],"offset":offset,"bytes":len(data),"sha256":hashlib.sha256(data).hexdigest()})
            offset+=len(data)
        assert len(levels)==11 and offset==5592404
        meta[kind]={"file":path.name,"sha256":hashlib.sha256(raw).hexdigest(),"bytes":offset,"levels":desc,"rgb_space":"srgb" if kind=="albedo_height" else "linear","alpha_space":"linear"}
    (output/"mips.json").write_text(json.dumps(meta,indent=2))
    return meta
