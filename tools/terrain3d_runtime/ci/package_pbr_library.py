"""Assemble runtime-only material data from verified CI 46282810038."""
import sys,pathlib,json,hashlib,shutil
from PIL import Image
source=pathlib.Path(sys.argv[1])
package=pathlib.Path(sys.argv[2])
catalog=json.loads((package/"addons/terraforge_native/material_catalog.json").read_text())
dest=package/"materials/library"
dest.mkdir(parents=True,exist_ok=False)
report=[]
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
        report.append({"category":category,"id":aid,"source_dimensions_m":entry.get("source_dimensions_m"),"scale_m":entry.get("scale_m")})
assert len(report)==20
(dest/"library.json").write_text(json.dumps({"source_run":46282810038,"materials":report},indent=2))
(dest/"LICENSE.txt").write_text("Powered by Poly Haven. Source materials CC0-1.0. See source.json in each material directory.\n")
print("TF_PACKAGE_ASSEMBLY_OK",len(report),sum(p.stat().st_size for p in dest.rglob("*") if p.is_file()))
