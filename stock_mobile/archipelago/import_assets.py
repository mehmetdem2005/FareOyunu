"""Fail-closed assembly: original rig, existing TerraForge PBR resources, CC0 3D meshes."""
import hashlib,json,pathlib,shutil,sys,urllib.request
from urllib.parse import urlparse
project=pathlib.Path(sys.argv[1])
library=pathlib.Path(sys.argv[2])
out=project/"archipelago"
assets=out/"models"
assets.mkdir(exist_ok=True)
def fetch(url):
    if urlparse(url).scheme!="https": raise ValueError(url)
    request=urllib.request.Request(url,headers={"User-Agent":"FareOyunu-Archipelago/1.0"})
    with urllib.request.urlopen(request,timeout=120) as r: return r.read()
mouse=fetch("https://raw.githubusercontent.com/mehmetdem2005/Fare/a671bb58da9efdccaeec472a88273cd54fcc8943/assets/mouse/mouse_r39_corrected.glb")
assert hashlib.sha1(b"blob "+str(len(mouse)).encode()+b"\0"+mouse).hexdigest()=="ff16a733387aafb48951917aed650a0a53787b5f"
(assets/"mouse_r39_corrected.glb").write_bytes(mouse)
libs=list(library.rglob("materials/library/library.json"))
assert len(libs)==1,libs
src=libs[0].parent
mats=["vegetation/grass_ground","forest/forrest_ground_03","coast/damp_beach_sand","rock/rock_face","gravel/dry_river_pebbles","soil/dirt"]
for name in mats:
    dest=out/"materials"/name
    dest.mkdir(parents=True,exist_ok=True)
    for file in ["albedo_height_mips.res","normal_roughness_mips.res","mips.json","source.json"]:
        shutil.copy2(src/name/file,dest/file)
shutil.copy2(src/"LICENSE.txt",out/"materials/LICENSE.txt")
def entries(node):
    if isinstance(node,dict):
        if "url" in node: yield node
        else:
            for item in node.values(): yield from entries(item)
def verify(entry,data):
    if entry.get("md5"): assert hashlib.md5(data).hexdigest()==entry["md5"]
    if entry.get("size"): assert len(data)==entry["size"]
    return data
provenance={"mouse_git_blob":"ff16a733387aafb48951917aed650a0a53787b5f","terraforge_run":46286816525,"materials":mats,"models":{}}
for aid in ["pine_tree_01","island_tree_03","boulder_01"]:
    api=json.loads(fetch("https://api.polyhaven.com/files/"+aid))
    def candidates(node,path=()):
        if isinstance(node,dict):
            if "url" in node and node["url"].lower().endswith(".gltf"):
                yield (path,node)
            else:
                for k,v in node.items(): yield from candidates(v,path+(k,))
    opts=list(candidates(api))
    assert opts,aid
    # Prefer 1k maps; where offered, prefer actual LOD variants.
    opts.sort(key=lambda p:(0 if "1k" in "/".join(p[0]).lower() else 1,0 if "lod2" in "/".join(p[0]).lower() else 1,p[1].get("size",0)))
    path,entry=opts[0]
    dest=assets/aid
    dest.mkdir(exist_ok=True)
    raw=verify(entry,fetch(entry["url"]))
    gltf=json.loads(raw)
    deps=entry.get("include",{})
    # Preserve original relative URI paths, never traverse output directory.
    for item in gltf.get("buffers",[])+gltf.get("images",[]):
        uri=item.get("uri","")
        if not uri or uri.startswith("data:"): continue
        rel=pathlib.PurePosixPath(uri)
        assert not rel.is_absolute() and ".." not in rel.parts,uri
        info=deps.get(uri) or deps.get("./"+uri)
        if info is None:
            matches=[v for k,v in deps.items() if pathlib.PurePosixPath(k).name==rel.name and isinstance(v,dict) and "url" in v]
            assert len(matches)==1,(aid,uri,list(deps))
            info=matches[0]
        target=dest/rel
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(verify(info,fetch(info["url"])))
    (dest/"model.gltf").write_bytes(raw)
    provenance["models"][aid]={"license":"CC0-1.0","url":entry["url"],"sha256":hashlib.sha256(raw).hexdigest(),"api_path":path}
    print("ARCHIPELAGO_MODEL_OK",aid,path,flush=True)
(out/"asset_provenance.json").write_text(json.dumps(provenance,indent=2))
print("ARCHIPELAGO_ASSETS_OK")
