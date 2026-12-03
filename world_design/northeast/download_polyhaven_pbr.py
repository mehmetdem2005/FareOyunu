import concurrent.futures as cf, hashlib, json, pathlib, sys, time, urllib.request, urllib.error
from PIL import Image
OUT=pathlib.Path(sys.argv[1]); OUT.mkdir(parents=True,exist_ok=True)
IDS="sparse_grass withered_grass dry_ground_rocks rock_ground rock_face_03 sandy_gravel lichen_rock grass_ground dirt brown_mud_dry dry_ground_01 forest_ground_06 rocky_terrain_02 stony_dirt_path grass_path_2 rocky_trail rocks_ground_02 rock_ground_02 rocky_gravel rock_face cliff_side aerial_rocks_02 rocky_terrain mossy_rock excavated_soil_wall gravelly_sand low_tide_rocks coast_sand_01".split()
MAPS={"Albedo":["Diffuse","diff","Albedo"],"Normal_OpenGL":["nor_gl","Normal (GL)"],"Roughness":["Rough","rough","Roughness"],"AO":["AO","ao","Ambient Occlusion"]}
def get(url):
    for i in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url,headers={"User-Agent":"FareOyunu-TerrainAssetPipeline/1.0 (Poly Haven asset acquisition)"}),timeout=40) as r: return r.read()
        except (OSError,urllib.error.URLError) as e:
            if getattr(e,"code",None)==404 or i==3: raise
            time.sleep(2**i)
def asset(slug):
    result={"id":slug,"source":"https://polyhaven.com/a/"+slug,"maps":{},"errors":[]}
    try: data=json.loads(get("https://api.polyhaven.com/files/"+slug))
    except Exception as e:
        result["errors"].append(str(e)); return result
    for label,keys in MAPS.items():
        try:
            group=next((data[k] for k in keys if k in data),{})
            files=group.get("1k",{})
            fmt=next((f for f in ("png","jpg") if f in files),None)
            if not fmt: raise ValueError("No original 1k PNG/JPG for "+label)
            entry=files[fmt]; raw=get(entry["url"])
            if "size" in entry: assert len(raw)==entry["size"],"size mismatch"
            if "md5" in entry: assert hashlib.md5(raw).hexdigest()==entry["md5"],"MD5 mismatch"
            import io
            im=Image.open(io.BytesIO(raw));im.load()
            assert im.size==(1024,1024),str(im.size)
            path=OUT/slug/(label+"."+fmt); path.parent.mkdir(exist_ok=True);path.write_bytes(raw)
            result["maps"][label]={"path":str(path.relative_to(OUT)),"url":entry["url"],"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"size":list(im.size),"format":fmt,"mode":im.mode}
            if label=="Roughness":
                h=im.convert("L").histogram();n=sum(h)
                result["roughness_mean"]=sum(i*c for i,c in enumerate(h))/n/255
        except Exception as e: result["errors"].append(label+": "+str(e))
    return result
with cf.ThreadPoolExecutor(max_workers=4) as pool: results=list(pool.map(asset,IDS))
count=sum(len(x["maps"]) for x in results)
report={"source":"Poly Haven","license":"CC0","resolution":"1k","requested_materials":28,"requested_maps":112,"downloaded_maps":count,"complete_materials":sum(len(x["maps"])==4 for x in results),"assets":results}
(OUT/"manifest.json").write_text(json.dumps(report,indent=2))
(OUT/"README.txt").write_text("Poly Haven CC0 original maps only. Albedo is sRGB; OpenGL normal, roughness, and AO are linear. Original roughness maps preserved. Higher roughness = matte, lower = shinier. No height, displacement, metallic or packed ARM maps downloaded. No Godot scene changes.\n")
print(json.dumps({"count":count,"complete":report["complete_materials"],"errors":[{"id":x["id"],"errors":x["errors"]} for x in results if x["errors"]]},indent=2))
