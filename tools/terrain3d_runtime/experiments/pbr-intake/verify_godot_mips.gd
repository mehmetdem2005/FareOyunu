extends SceneTree

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(1)
		return
	var root:=args[0]
	var file:=FileAccess.open(root.path_join("category.json"),FileAccess.READ)
	if file==null:
		push_error("TF_MIPS_GODOT_FAIL missing category")
		quit(1)
		return
	var cat: Variant=JSON.parse_string(file.get_as_text())
	if not cat is Dictionary:
		quit(1)
		return
	for material: Dictionary in cat["materials"]:
		if material["status"]!="verified":
			quit(1)
			return
		var path:=root.path_join(str(material["id"])).path_join("mips")
		var descriptor:=FileAccess.open(path.path_join("mips.json"),FileAccess.READ)
		if descriptor==null:
			quit(1)
			return
		var maps: Dictionary=JSON.parse_string(descriptor.get_as_text())
		for kind: String in ["albedo_height","normal_roughness"]:
			var d: Dictionary=maps[kind]
			var raw:=FileAccess.get_file_as_bytes(path.path_join(str(d["file"])))
			if raw.size()!=5592404:
				quit(1)
				return
			var img:=Image.create_from_data(1024,1024,true,Image.FORMAT_RGBA8,raw)
			if img==null or img.is_empty() or img.get_mipmap_count()!=10 or img.get_data()!=raw:
				push_error("TF_MIPS_GODOT_FAIL chain")
				quit(1)
				return
			for level: int in range(11):
				if img.get_mipmap_offset(level)!=int(d["levels"][level]["offset"]):
					push_error("TF_MIPS_GODOT_FAIL offset")
					quit(1)
					return
			var out:=path.path_join(kind+"_mips.res")
			if ResourceSaver.save(img,out,ResourceSaver.FLAG_COMPRESS)!=OK:
				quit(1)
				return
			var saved:=ResourceLoader.load(out,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
			if saved==null or saved.get_data()!=raw or saved.get_mipmap_count()!=10:
				push_error("TF_MIPS_GODOT_FAIL reload")
				quit(1)
				return
			print("TF_MIPS_GODOT_OK ",material["id"]," ",kind," levels=11 bytes=",raw.size())
	quit(0)
