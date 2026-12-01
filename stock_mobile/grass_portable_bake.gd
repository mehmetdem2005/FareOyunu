extends SceneTree
const ROOT="res://grass_ground/runtime/"
const OUT="res://grass_ground/portable/"
func _initialize() -> void:
	var err:=_bake()
	quit(err)

func _bake() -> int:
	DirAccess.make_dir_recursive_absolute(OUT)
	var alb:=Image.load_from_file(ROOT+"albedo_height.png")
	var nrm:=Image.load_from_file(ROOT+"normal_rough.png")
	var arm:=Image.load_from_file(ROOT+"ao_rough_metal.png")
	for im in [alb,nrm,arm]:
		if im==null or im.is_empty() or im.get_size()!=Vector2i(1024,1024):
			push_error("STOCK_PORTABLE_FAIL source")
			return 1
		im.convert(Image.FORMAT_RGBA8)
	alb.generate_mipmaps()
	nrm.generate_mipmaps(true)
	arm.generate_mipmaps()
	var n:=nrm.get_data()
	var a:=arm.get_data()
	if n.size()!=a.size():
		return 1
	var packed:=PackedByteArray()
	packed.resize(n.size())
	var metal:=a[2]
	var varies:=false
	for i in range(0,n.size(),4):
		packed[i]=n[i]
		packed[i+1]=n[i+1]
		packed[i+2]=n[i+3]
		packed[i+3]=a[i]
		if a[i+2]!=metal:
			varies=true
	var surface:=Image.create_from_data(1024,1024,true,Image.FORMAT_RGBA8,packed)
	var images: Dictionary={"albedo":alb,"surface":surface}
	if varies:
		images["metal"]=arm
	var manifest: Dictionary={"metal_varies":varies,"metal_constant":float(metal)/255.0,"formats":[]}
	for mode in ["raw","astc","etc2"]:
		var ok:=true
		for key in images:
			var im: Image=images[key].duplicate()
			if mode!="raw":
				var codec:=Image.COMPRESS_ASTC if mode=="astc" else Image.COMPRESS_ETC2
				var e:=im.compress_from_channels(codec,Image.USED_CHANNELS_RGBA,Image.COMPRESS_PROFILE_MAX_QUALITY)
				var expected:=Image.FORMAT_ASTC_4x4 if mode=="astc" else Image.FORMAT_ETC2_RGBA8
				if e!=OK or im.get_format()!=expected or not im.has_mipmaps():
					print("STOCK_PORTABLE_CODEC_UNAVAILABLE ",mode," ",key," ",e," format=",im.get_format())
					ok=false
					break
			if ResourceSaver.save(im,OUT+mode+"_"+key+".res")!=OK:
				ok=false
				break
			print("STOCK_PORTABLE_BAKED ",mode," ",key," bytes=",im.get_data().size())
		if ok:
			manifest.formats.append(mode)
		else:
			for key in images:
				DirAccess.remove_absolute(OUT+mode+"_"+key+".res")
	if not manifest.formats.has("raw"):
		return 1
	var out:=FileAccess.open(OUT+"manifest.json",FileAccess.WRITE)
	if out==null:
		return 1
	out.store_string(JSON.stringify(manifest))
	out.close()
	print("STOCK_PORTABLE_BAKE_OK ",JSON.stringify(manifest))
	return 0
