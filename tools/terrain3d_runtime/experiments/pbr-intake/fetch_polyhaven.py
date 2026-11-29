"""Explicit offline asset acquisition; Powered by Poly Haven (CC0).
No auto-download from the game/editor. Strictly select 1K PNG files.
"""
import hashlib,json,pathlib,urllib.request,urllib.parse,sys
import png
from PIL import Image
from validate import validate,pack
UA="TerraForge-FareOyunu-PBR-Offline/1.0"
CATALOG=json.loads(pathlib.Path(__file__).with_name("catalog.json").read_text())
ASSETS=tuple(m["id"] for c in CATALOG for m in c["materials"])+("rocky_terrain",)
def fetch(url,limit):
    parsed=urllib.parse.urlparse(url)
    if parsed.scheme!="https" or parsed.hostname not in ("api.polyhaven.com","dl.polyhaven.org","dl.polyhaven.com"): raise ValueError("host")
    with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":UA}),timeout=60) as r:
        final=urllib.parse.urlparse(r.geturl())
        if final.scheme!="https" or final.hostname not in ("api.polyhaven.com","dl.polyhaven.org","dl.polyhaven.com"): raise ValueError("redirect")
        raw=r.read(limit+1)
    if len(raw)>limit: raise ValueError("download bound")
    return raw
def select_map(info,kind):
    keys={"albedo":("Diffuse","diff"),"normal":("nor_gl",),"roughness":("Rough","rough"),"height":("Displacement","disp")}[kind]
    for key in keys:
        item=info.get(key,{}).get("1k",{}).get("png")
        if isinstance(item,dict) and isinstance(item.get("url"),str): return item
    raise ValueError(f"missing 1k PNG for {kind}; available channels={sorted(info)}")

def normalize_source(raw,kind,dest):
    """Retain original externally; decode PNG sample values explicitly."""
    w,h,rows,meta=png.Reader(bytes=raw).asDirect()
    depth=meta["bitdepth"]; planes=meta["planes"]; grey=meta["greyscale"]
    print("TF_PBR_SOURCE_FORMAT",kind,w,h,depth,planes,grey,flush=True)
    if (w,h)!=(1024,1024) or depth not in (8,16): raise ValueError("source PNG format")
    if kind=="height" and depth!=16: raise ValueError("actual 16-bit source required")
    target_depth=16 if kind=="height" else 8
    target_grey=kind in ("roughness","height")
    def samples():
        for row in rows:
            out=[]
            for i in range(0,len(row),planes):
                pixel=row[i:i+planes]
                rgb=[pixel[0]]*3 if grey else pixel[:3]
                if target_grey:
                    if not grey and not (rgb[0]==rgb[1]==rgb[2]): raise ValueError("non-grayscale scalar source")
                    vals=[rgb[0]]
                else:
                    if grey: raise ValueError("color/normal source must be RGB")
                    vals=rgb
                out.extend((int(v)*255+32767)//65535 if depth==16 and target_depth==8 else int(v) for v in vals)
            yield out
    with dest.open("wb") as f:
        png.Writer(w,h,greyscale=target_grey,bitdepth=target_depth).write(f,samples())
    return {"bitdepth":depth,"planes":planes,"greyscale":grey,"canonical_bitdepth":target_depth}

def acquire(asset,root):
    if asset not in ASSETS: raise ValueError("asset")
    root=pathlib.Path(root)/asset;root.mkdir(parents=True,exist_ok=False)
    info=json.loads(fetch("https://api.polyhaven.com/files/"+asset,4*1024*1024))
    m={"source_id":asset,"source_url":"https://polyhaven.com/a/"+asset,"license":"CC0-1.0","normal_convention":"OpenGL","maps":{},"credit":"Powered by Poly Haven"}
    for kind in ("albedo","normal","roughness","height"):
        item=select_map(info,kind)
        raw=fetch(item["url"],32*1024*1024)
        if "md5" in item and hashlib.md5(raw).hexdigest()!=item["md5"]: raise ValueError("source md5")
        if "size" in item and len(raw)!=item["size"]: raise ValueError("source size")
        name=kind+".png";p=root/name
        source=root/("source_"+name);source.write_bytes(raw)
        fmt=normalize_source(raw,kind,p)
        m["maps"][kind]={"file":name,"sha256":hashlib.sha256(p.read_bytes()).hexdigest(),"color_space":"srgb" if kind=="albedo" else "linear","download_url":item["url"],"source_file":source.name,"source_sha256":hashlib.sha256(raw).hexdigest(),"source_format":fmt}
    validate(root,m)
    (root/"source.json").write_text(json.dumps(m,indent=2))
    pack(root,m,root/"packed")
    print("TF_PBR_REAL_OK",asset,flush=True)
if __name__=="__main__":
    # Backward compatible smoke acquisition. Category builds use build_library.py.
    for a in ("forrest_ground_01","rocky_terrain","forrest_sand_01"): acquire(a,sys.argv[1])
