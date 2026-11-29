"""Offline input contract; does not assert that provenance claims are true."""
import hashlib, pathlib
from PIL import Image
def validate(root, manifest):
    root=pathlib.Path(root).resolve()
    if manifest.get("license") not in ("CC0-1.0","CC-BY-4.0") or not str(manifest.get("source_url","")).startswith("https://") or not manifest.get("source_id"): raise ValueError("provenance")
    if manifest.get("normal_convention")!="OpenGL": raise ValueError("normal convention")
    maps=manifest["maps"]
    if set(maps)!={"albedo","normal","roughness","height"}: raise ValueError("maps")
    used=set()
    for kind,item in maps.items():
        p=(root/item["file"]).resolve()
        if not p.is_relative_to(root) or p in used: raise ValueError("path")
        used.add(p)
        if hashlib.sha256(p.read_bytes()).hexdigest()!=item["sha256"]: raise ValueError("hash")
        with Image.open(p) as im:
            im.load()
            if im.size!=(1024,1024) or im.format!="PNG": raise ValueError("size/format")
            if kind in ("albedo","normal") and im.mode!="RGB": raise ValueError("RGB")
            if kind=="roughness" and im.mode!="L": raise ValueError("roughness")
            if kind=="height" and im.mode not in ("I;16","I;16L","I;16B"): raise ValueError("16-bit height")
            if item.get("color_space")!=("srgb" if kind=="albedo" else "linear"): raise ValueError("color space")
    return True

def pack(root,manifest,destination):
    """Terrain3D RGBA channel layout. Preserve 16-bit source separately."""
    validate(root,manifest)
    import tempfile,shutil
    root=pathlib.Path(root); dst=pathlib.Path(destination)
    if dst.exists(): raise FileExistsError(dst)
    dst.parent.mkdir(parents=True,exist_ok=True)
    tmp=pathlib.Path(tempfile.mkdtemp(prefix=".pbr-",dir=dst.parent))
    try:
        def read(kind):
            with Image.open(root/manifest["maps"][kind]["file"]) as im: return im.copy()
        a,n,r,h=(read(k) for k in ("albedo","normal","roughness","height"))
        # Linear rounded 16->8 alpha quantization, not a terrain heightmap.
        alpha=Image.new("L",h.size)
        alpha.putdata([(int(v)*255+32767)//65535 for v in (h.get_flattened_data() if hasattr(h,"get_flattened_data") else h.getdata())])
        for name,rgb,channel in (("albedo_height",a,alpha),("normal_roughness",n,r)):
            rgb.putalpha(channel); rgb.save(tmp/(name+".png"))
        if dst.exists(): raise FileExistsError(dst)
        tmp.rename(dst)
        return {p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(dst.glob("*.png"))}
    finally:
        if tmp.exists(): shutil.rmtree(tmp)
