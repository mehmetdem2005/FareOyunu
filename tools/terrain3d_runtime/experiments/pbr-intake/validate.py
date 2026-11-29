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
