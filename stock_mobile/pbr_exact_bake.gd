extends SceneTree

const ROOT="res://grass_ground/runtime/"
const OUT="res://grass_ground/pbr_exact/"

func _initialize() -> void:
	var n:=Image.load_from_file(ROOT+"normal_rough.png")
	var a:=Image.load_from_file(ROOT+"ao_rough_metal.png")
	if n==null or a==null or n.get_size()!=Vector2i(1024,1024) or a.get_size()!=n.get_size():
		quit(1)
		return
	if n.generate_mipmaps(true)!=OK or a.generate_mipmaps(false)!=OK:
		quit(1)
		return
	n.convert(Image.FORMAT_RGBA8)
	a.convert(Image.FORMAT_RGBA8)
	var nb:=n.get_data()
	var ab:=a.get_data()
	if nb.size()!=ab.size() or nb.size()!=5592404:
		quit(1)
		return
	var packed:=nb.duplicate()
	for i in range(0,nb.size(),4):
		if ab[i+2]!=0:
			push_error("PBR_EXACT_FAIL nonzero metallic")
			quit(1)
			return
		packed[i+2]=ab[i]
	var image:=Image.create_from_data(1024,1024,true,Image.FORMAT_RGBA8,packed)
	if image==null or image.get_data()!=packed:
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(OUT)
	var path:=OUT+"surface.res"
	if ResourceSaver.save(image,path)!=OK:
		quit(1)
		return
	var info: Dictionary={"format":"RGBA8","bytes":packed.size(),"metal_constant":0.0,"all_mips_verified":true,"surface_sha256":FileAccess.get_sha256(path),"normal_sha256":FileAccess.get_sha256(ROOT+"normal_rough.png"),"arm_sha256":FileAccess.get_sha256(ROOT+"ao_rough_metal.png")}
	var f:=FileAccess.open(OUT+"manifest.json",FileAccess.WRITE)
	if f==null:
		quit(1)
		return
	f.store_string(JSON.stringify(info))
	f.close()
	print("STOCK_EXACT_BAKE ",JSON.stringify(info))
	quit()
