"""Fetch exact CC-BY Sketchfab UID from Objaverse's public redistribution.
No private API, authentication or unrelated substitutes. Validate source metadata and GLB clips."""
import gzip,json,pathlib,struct,urllib.request
UID="38007d947ae74dea83988cb0b08ee053"
BASE="https://huggingface.co/datasets/allenai/objaverse/resolve/main/"
def fetch(url):
    with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"FareOyunu-asset-validation/1.0"}),timeout=120) as r:return r.read()
paths=json.loads(gzip.decompress(fetch(BASE+"object-paths.json.gz")))
assert UID in paths,"Exact selected model not present in Objaverse"
path=paths[UID]
assert path.startswith("glbs/") and path.endswith(UID+".glb")
group=path.split("/")[1]
meta=json.loads(gzip.decompress(fetch(BASE+"metadata/"+group+".json.gz")))[UID]
lic=meta.get("license",{})
print("OBJAVERSE_ATTRIBUTION",meta.get("name"),meta.get("user"),lic)
assert "by" in str(lic).lower() and "nc" not in str(lic).lower() and "nd" not in str(lic).lower()
data=fetch(BASE+path)
assert data[:4]==b"glTF" and struct.unpack_from("<I",data,8)[0]==len(data)
n,kind=struct.unpack_from("<II",data,12);assert kind==0x4e4f534a
g=json.loads(data[20:20+n]); names=[a.get("name","") for a in g.get("animations",[])]
print("ANIMATIONS",names,"BYTES",len(data))
assert all(any(k in s.lower() for s in names) for k in ("run","roar","idle")), "Missing required named animation; inspect original before using"
assert g.get("skins") and g.get("meshes")
out=pathlib.Path("gameplay/trex/assets");out.mkdir(parents=True,exist_ok=True)
(out/"trex.glb").write_bytes(data)
import hashlib
(out/"SOURCE.json").write_text(json.dumps({"uid":UID,"url":"https://sketchfab.com/3d-models/none-"+UID,"redistribution":BASE+path,"sha256":hashlib.sha256(data).hexdigest(),"animations":names,"license":lic,"creator":meta.get("user"),"name":meta.get("name")},indent=2))
