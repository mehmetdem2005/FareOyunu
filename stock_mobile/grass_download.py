#!/usr/bin/env python3
"""Fetch actual CC0 Poly Haven maps; retain originals and pack runtime channels."""
import hashlib, json, pathlib, sys, urllib.request, urllib.parse, time
import numpy as np
from PIL import Image
root=pathlib.Path(sys.argv[1])/"grass_ground"
orig=root/"originals"
runtime=root/"runtime"
orig.mkdir(parents=True,exist_ok=True)
runtime.mkdir(exist_ok=True)
asset="grass_ground"
api="https://api.polyhaven.com/files/"+asset
def fetch(url):
    assert urllib.parse.urlparse(url).scheme=="https",url
    for i in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"FareOyunu/1.0 (CC0 game asset)"}),timeout=90) as r:
                return r.read()
        except Exception:
            if i==2: raise
            time.sleep(i+1)
metadata=json.loads(fetch(api))
(root/"polyhaven-files.json").write_text(json.dumps(metadata,indent=2))
maps={}
def walk(node):
    if isinstance(node,dict):
        if isinstance(node.get("url"),str):
            url=node["url"]
            name=urllib.parse.urlparse(url).path.rsplit("/",1)[-1]
            if name.startswith(asset+"_") and name.endswith("_1k.png"):
                maps[name[len(asset)+1:-len("_1k.png")]]=node
        for value in node.values(): walk(value)
    elif isinstance(node,list):
        for value in node: walk(value)
walk(metadata)
print("POLYHAVEN_MAPS",sorted(maps),flush=True)
required={"ao","arm","diff","disp","nor_dx","nor_gl","rough"}
assert required.issubset(maps), (required-set(maps),sorted(maps))
manifest={}
for key,row in sorted(maps.items()):
    url=row["url"]
    assert urllib.parse.urlparse(url).hostname in ("dl.polyhaven.org","dl.polyhaven.com"),url
    data=fetch(url)
    if row.get("size"): assert len(data)==int(row["size"]),(key,len(data),row["size"])
    if row.get("md5"): assert hashlib.md5(data).hexdigest().lower()==row["md5"].lower(),key
    p=orig/(asset+"_"+key+"_1k.png")
    p.write_bytes(data)
    with Image.open(p) as im:
        assert im.size==(1024,1024),(key,im.size)
    manifest[key]={"url":url,"sha256":hashlib.sha256(data).hexdigest(),"bytes":len(data)}
    print("POLYHAVEN_DOWNLOADED",key,len(data),flush=True)
def image(key): return Image.open(orig/(asset+"_"+key+"_1k.png"))
def gray(key):
    with image(key) as im:
        ar=np.asarray(im)
        if ar.ndim==3: ar=ar[:,:,0]
        if ar.dtype==np.uint8: return ar.copy()
        if np.issubdtype(ar.dtype,np.integer):
            return np.rint(np.clip(ar.astype(np.float64),0,65535)/257.0).astype(np.uint8)
        raise ValueError((key,ar.dtype))
with image("diff") as im: albedo=np.asarray(im.convert("RGB"))
with image("nor_gl") as im: normal=np.asarray(im.convert("RGB"))
with image("arm") as im: arm=np.asarray(im.convert("RGB")).copy()
rough=gray("rough")
ao=gray("ao")
height=gray("disp")
arm[:,:,0]=ao
arm[:,:,1]=rough
Image.fromarray(np.dstack((albedo,height))).save(runtime/"albedo_height.png")
Image.fromarray(np.dstack((normal,rough))).save(runtime/"normal_rough.png")
Image.fromarray(arm).save(runtime/"ao_rough_metal.png")
(root/"manifest.json").write_text(json.dumps({"asset":asset,"source":"https://polyhaven.com/a/grass_ground","license":"CC0","resolution":"1k","width_m":2.5,"originals":manifest,"packing":{"albedo_height":"diff RGB + disp A","normal_rough":"nor_gl RGB + rough A","ao_rough_metal":"AO R + rough G + original ARM metallic B"}},indent=2))
(root/"README_TR.txt").write_text("Poly Haven Grass Ground / Charlotte Baglioni / CC0\nhttps://polyhaven.com/a/grass_ground\n1K PNG özgün haritaları originals klasöründe, mobilde kullanılan paketlenmiş haritalar runtime klasöründedir. GL normal aktif, DX alternatif kopya. Displacement parallax olarak kullanılır; fiziksel arazi geometrisi değişmez. Roughness ve AO ayrı orijinal kaynaklardan alınır; ARM metallic kullanılır.\n")
print("POLYHAVEN_READY",len(manifest),flush=True)
