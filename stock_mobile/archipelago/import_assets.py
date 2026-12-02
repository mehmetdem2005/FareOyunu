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
# Only compact authored game assets enter the runtime package.
import subprocess
subprocess.run([sys.executable,str(pathlib.Path(__file__).with_name("build_mobile_nature.py")),str(assets)],check=True)
report=json.loads((assets/"mobile_nature.json").read_text())
provenance={"mouse_git_blob":"ff16a733387aafb48951917aed650a0a53787b5f","terraforge_run":46286816525,"materials":mats,"nature_source":"original procedural textured game geometry, not scans","models":report}
(out/"asset_provenance.json").write_text(json.dumps(provenance,indent=2))
print("ARCHIPELAGO_ASSETS_OK")
