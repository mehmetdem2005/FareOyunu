"""Offline adapter for the existing square, 512-region native bake contract.
No production runtime changes, no padding or resampling.
"""
import json,hashlib,pathlib,math
def adapt(root):
    root=pathlib.Path(root)
    m=json.loads((root/"world.json").read_text())
    w,h=m["width"],m["height"]; sp=m["spacing_m"]
    if type(w) is not int or type(h) is not int or w!=h or w<512 or w>4096 or w%512 or sp!=.25:
        raise ValueError("native contract requires square aligned 25cm grid")
    if m["format"]!="float32_le_meters" or m["bytes"]!=w*h*4: raise ValueError("format")
    p=root/"height.r32"; d=hashlib.sha256()
    with p.open("rb") as f:
        while block:=f.read(1024*1024): d.update(block)
    if p.stat().st_size!=m["bytes"] or d.hexdigest()!=m["sha256"]: raise ValueError("integrity")
    return {"samples":w,"spacing_m":sp,"region_samples":512,"regions":(w//512)**2,"height_format":m["format"],"sha256":m["sha256"],"extent_m":(w-1)*sp,"seed":m["config"]["seed"],"height_min_m":m["height_min_m"],"height_max_m":m["height_max_m"]}
