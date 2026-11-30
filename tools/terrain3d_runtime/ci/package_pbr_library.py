"""Assemble runtime-only material data from verified CI 46282810038."""
import sys,pathlib,json,hashlib,shutil,urllib.request,urllib.parse
import numpy as np
from PIL import Image
source=pathlib.Path(sys.argv[1])
package=pathlib.Path(sys.argv[2])
catalog=json.loads((package/"addons/terraforge_native/material_catalog.json").read_text())
dest=package/"materials/library"
dest.mkdir(parents=True,exist_ok=False)
report=[]
def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def fetch(url,limit):
    allowed={"api.polyhaven.com","dl.polyhaven.org","dl.polyhaven.com"}
    parsed=urllib.parse.urlparse(url)
    assert parsed.scheme=="https" and parsed.hostname in allowed
    with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"TerraForge-source-audit/1.0"}),timeout=60) as response:
        final=urllib.parse.urlparse(response.geturl())
        assert final.scheme=="https" and final.hostname in allowed
        raw=response.read(limit+1)
    assert len(raw)<=limit
    return raw

def source_archive(material,out,entry,aid):
    original=json.loads((material/"source.json").read_text())
    archive=out/"originals"
    archive.mkdir()
    (archive/".gdignore").write_text("")
    assert set(original["maps"])=={"albedo","normal","roughness","height"}
    records={}
    canonical={}
    for kind,item in original["maps"].items():
        source=material/item["source_file"]
        normalized=material/item["file"]
        assert digest(source)==item["source_sha256"] and digest(normalized)==item["sha256"]
        shutil.copyfile(source,archive/("source_"+kind+".png"))
        shutil.copyfile(normalized,archive/(kind+".png"))
        with Image.open(normalized) as im:
            im.load()
            assert im.size==(1024,1024)
            canonical[kind]=np.asarray(im).copy()
            if kind=="height":
                assert im.mode in ("I;16","I;16L","I;16B","I")
        records[kind]={"status":"verified","original":"originals/source_"+kind+".png","canonical":"originals/"+kind+".png","sha256":item["source_sha256"],"canonical_sha256":item["sha256"],"download_url":item["download_url"],"source_format":item["source_format"],"color_space":item["color_space"]}
    for name,rgb,alpha in (("albedo_height","albedo","height"),("normal_roughness","normal","roughness")):
        raw=(material/"mips"/(name+".rgba8")).read_bytes()
        packed=np.frombuffer(raw[:1024*1024*4],dtype=np.uint8).reshape(1024,1024,4)
        expect=canonical[alpha]
        if alpha=="height":
            expect=((expect.astype(np.uint32)*255+32767)//65535).astype(np.uint8)
        assert np.array_equal(packed[:,:,:3],canonical[rgb])
        assert np.array_equal(packed[:,:,3],expect)
    info=json.loads(fetch("https://api.polyhaven.com/files/"+aid,4*1024*1024))
    for kind,aliases in (("ao",{"ao","ambientocclusion","ambient_occlusion"}),("metallic",{"metal","metallic","metalness"})):
        item=None
        for key,values in info.items():
            if key.lower().replace(" ","_") in aliases:
                candidate=values.get("1k",{}).get("png")
                if isinstance(candidate,dict) and isinstance(candidate.get("url"),str):
                    item=candidate
                    break
        if item is None:
            records[kind]={"status":"no_standalone_1k_png","available_keys":sorted(info)}
            continue
        raw=fetch(item["url"],32*1024*1024)
        if "md5" in item:
            assert hashlib.md5(raw).hexdigest()==item["md5"]
        if "size" in item:
            assert len(raw)==item["size"]
        target=archive/("source_"+kind+".png")
        target.write_bytes(raw)
        with Image.open(target) as im:
            im.load()
            assert im.format=="PNG" and im.size==(1024,1024)
        records[kind]={"status":"verified","original":"originals/"+target.name,"sha256":digest(target),"download_url":item["url"],"color_space":"linear"}
    dims=entry.get("source_dimensions_m")
    dims_m=None
    if isinstance(dims,list) and len(dims)>=2 and all(isinstance(v,(int,float)) and v>0 for v in dims[:2]):
        dims_m=[float(v)/1000.0 for v in dims]
    meta={"schema":1,"source_id":aid,"source_url":original["source_url"],"license":original["license"],"normal_convention":"OpenGL","source_dimensions_mm":dims,"source_dimensions_m":dims_m,"maps":records,"runtime_layout":{"albedo_height":"RGB sRGB albedo, A linear height quantized 16 to 8 bits","normal_roughness":"RGB linear OpenGL normal, A linear roughness"},"material_height_amplitude_m":None,"runtime_optional_maps_bound":False}
    (out/"original_sources.json").write_text(json.dumps(meta,indent=2))
    print("TF_SOURCE_MAPS_OK",aid,"dimensions_m",dims_m,"ao",records["ao"]["status"],"metallic",records["metallic"]["status"],flush=True)
    return meta

for cat in catalog:
    category=cat["id"]
    src=source/("terraforge-pbr-"+category)
    manifest=json.loads((src/"category.json").read_text())
    assert manifest["id"]==category
    expected={m["id"] for m in cat["materials"]}
    assert {m["id"] for m in manifest["materials"] if m["status"]=="verified"}==expected
    for entry in manifest["materials"]:
        aid=entry["id"]
        assert aid in expected and entry["status"]=="verified"
        material=src/aid
        out=dest/category/aid
        out.mkdir(parents=True)
        desc=json.loads((material/"mips/mips.json").read_text())
        assert set(desc)=={"albedo_height","normal_roughness"}
        for kind,d in desc.items():
            raw=(material/"mips"/d["file"]).read_bytes()
            assert len(raw)==5592404 and len(d["levels"])==11
            assert hashlib.sha256(raw).hexdigest()==d["sha256"]
            res=material/"mips"/(kind+"_mips.res")
            assert res.is_file() and res.stat().st_size>0
            shutil.copyfile(res,out/(kind+"_mips.res"))
        shutil.copyfile(material/"mips/mips.json",out/"mips.json")
        shutil.copyfile(material/"source.json",out/"source.json")
        with Image.open(material/"albedo.png") as im:
            im.resize((128,128),Image.Resampling.LANCZOS).save(out/"preview.png")
        meta=source_archive(material,out,entry,aid)
        report.append({"category":category,"id":aid,"source_dimensions_m":meta["source_dimensions_m"],"scale_m":entry.get("scale_m"),"source_manifest":"original_sources.json","source_maps":{k:v["status"] for k,v in meta["maps"].items()}})
assert len(report)==20
(dest/"library.json").write_text(json.dumps({"source_run":46282810038,"materials":report},indent=2))
(dest/"LICENSE.txt").write_text("Powered by Poly Haven. Source materials CC0-1.0. See source.json in each material directory.\n")
print("TF_PACKAGE_ASSEMBLY_OK",len(report),sum(p.stat().st_size for p in dest.rglob("*") if p.is_file()))
