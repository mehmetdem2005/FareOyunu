"""Produce complete project overlay, excluding only pre-existing material payloads.
Never modify or delete the input project. Keep native terrain region maps and metadata.
"""
import hashlib,json,pathlib,shutil,sys
src,dst=map(pathlib.Path,sys.argv[1:3])
assert (src/"project.godot").is_file() and not dst.exists()
dst.mkdir(parents=True)
def sha(p):
    h=hashlib.sha256()
    with p.open("rb") as f:
        for b in iter(lambda:f.read(1024*1024),b""):
            h.update(b)
    return h.hexdigest()
def texture(rel):
    parts=rel.parts
    # The original and packed catalog images are already in the installed project.
    # Keep JSON manifests, license and other metadata.
    if parts[:2]==("materials","library"):
        return rel.suffix.lower() in {".png",".jpg",".jpeg",".webp",".exr",".tga",".res",".rgba8",".ktx2",".dds",".hdr",".import"}
    if len(parts)==2 and parts[0]=="world":
        return rel.name in {k+s for k in ("soil","rock","sand","grass") for s in (".png","_texture.res",".png.import")}
    return False
skipped=[]; included=[]; total=0
for p in sorted(src.rglob("*")):
    if not p.is_file():
        continue
    rel=p.relative_to(src)
    assert not p.is_symlink()
    if rel.parts[0] in {".godot","reports","terraforge_data"}:
        continue
    if texture(rel):
        skipped.append({"path":rel.as_posix(),"sha256":sha(p),"bytes":p.stat().st_size})
        continue
    out=dst/rel
    out.parent.mkdir(parents=True,exist_ok=True)
    shutil.copy2(p,out)
    digest=sha(p)
    assert sha(out)==digest
    included.append({"path":rel.as_posix(),"sha256":digest,"bytes":p.stat().st_size})
    total+=p.stat().st_size
assert len(skipped)>=100
assert (dst/"project.godot").is_file()
assert (dst/"addons/terraforge_native/plugin.gd").is_file()
assert (dst/"world/world.json").is_file()
assert (dst/"play.tscn").is_file()
assert (dst/"materials/library/soil/dirt/original_sources.json").is_file()
assert any(x["path"].startswith("addons/terrain_3d/") and x["path"].endswith(".so") for x in included)
assert not any(texture(pathlib.Path(x["path"])) for x in included)
# Check exact reconstruction: all shipped input files are either in overlay or required local textures.
assert len(included)+len(skipped)==sum(1 for p in src.rglob("*") if p.is_file() and p.relative_to(src).parts[0] not in {".godot","reports","terraforge_data"})
(dst/"TF_OVERLAY_MANIFEST.json").write_text(json.dumps({"schema":1,"required_local_textures":skipped,"included":included,"policy":"overwrite only; no deletion; keep local textures and user terrain data"},indent=2))
(dst/"TF_GUNCELLEME.txt").write_text("Godot'u kapat. ZIP'in tamamini mevcut project.godot klasorune cikart ve ustune yaz. materials/library altindaki dokulari veya world altindaki eski dort yuzey dokusunu silme. Kendi sahnelerini, project.godot ve test dunya klasorunu yedekle: paket varsayilan sahneleri ve test dunyasini gunceller. Bu paket tek basina calismaz; orijinal PBR kaynakli tam paket gereklidir.\n",encoding="utf-8")
print("TF_NO_TEXTURE_PACKAGE_OK",len(included),"included",len(skipped),"retained texture files",total,"uncompressed bytes")
