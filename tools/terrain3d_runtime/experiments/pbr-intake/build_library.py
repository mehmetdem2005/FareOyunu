"""Independent category acquisition; failures remain visible and block full category PASS."""
import json,pathlib,sys,hashlib,traceback
from fetch_polyhaven import CATALOG,acquire,fetch
from mipmaps import generate

def build(category,root):
    cat=next(c for c in CATALOG if c["id"]==category)
    root=pathlib.Path(root);root.mkdir(parents=True,exist_ok=False)
    report={"id":category,"name_tr":cat["name_tr"],"materials":[]}
    # Fetch metadata once. Physical dimensions in official API are metres, if available.
    info=json.loads(fetch("https://api.polyhaven.com/assets?t=textures",16*1024*1024))
    for m in cat["materials"]:
        entry=dict(m)
        try:
            meta=info.get(m["id"])
            if not isinstance(meta,dict): raise ValueError("asset missing in official texture catalog")
            dims=meta.get("dimensions")
            if isinstance(dims,list) and len(dims)>=2 and all(isinstance(v,(int,float)) and v>0 for v in dims[:2]):
                entry["source_dimensions_m"]=dims
            entry["source_name"]=meta.get("name",m["id"])
            acquire(m["id"],root)
            path=root/m["id"]
            chains=generate(path/"packed",path/"mips")
            entry["mip_levels"]=11;entry["mip_bytes"]=sum(c["bytes"] for c in chains.values())
            entry["status"]="verified"
            print("TF_LIBRARY_OK",category,m["id"],entry["mip_bytes"],flush=True)
        except Exception as e:
            entry["status"]="failed";entry["error"]=str(e);traceback.print_exc()
        report["materials"].append(entry)
    (root/"category.json").write_text(json.dumps(report,ensure_ascii=False,indent=2))
    if any(m["status"]!="verified" for m in report["materials"]): raise SystemExit(1)
if __name__=="__main__": build(sys.argv[1],sys.argv[2])
