"""Explicit offline asset acquisition; Powered by Poly Haven (CC0).
No auto-download from the game/editor. Strictly select 1K PNG files.
"""
import hashlib,json,pathlib,urllib.request,urllib.parse,sys
from PIL import Image
from validate import validate,pack
UA="TerraForge-FareOyunu-PBR-Offline/1.0"
ASSETS=("forrest_ground_01","rocky_terrain","forrest_sand_01")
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
        name=kind+".png";p=root/name;p.write_bytes(raw)
        with Image.open(p) as im:
            im.load()
            if im.size!=(1024,1024):raise ValueError("source size")
        m["maps"][kind]={"file":name,"sha256":hashlib.sha256(raw).hexdigest(),"color_space":"srgb" if kind=="albedo" else "linear","download_url":item["url"]}
    validate(root,m)
    (root/"source.json").write_text(json.dumps(m,indent=2))
    pack(root,m,root/"packed")
    print("TF_PBR_REAL_OK",asset,flush=True)
if __name__=="__main__":
    for a in ASSETS: acquire(a,sys.argv[1])
