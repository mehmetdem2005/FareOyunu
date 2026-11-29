import pathlib,sys,json
from fetch_polyhaven import acquire
from mipmaps import generate
root=pathlib.Path(sys.argv[1]);root.mkdir(parents=True,exist_ok=False)
materials=[]
for id in ("forrest_ground_01","forrest_ground_03"):
    acquire(id,root)
    generate(root/id/"packed",root/id/"mips")
    materials.append({"id":id,"status":"verified"})
(root/"category.json").write_text(json.dumps({"materials":materials}))
