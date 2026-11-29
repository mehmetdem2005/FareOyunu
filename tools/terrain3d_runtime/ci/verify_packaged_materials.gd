extends SceneTree
func fail(msg: String) -> void:
	push_error("TF_PACKAGED_PBR_FAIL "+msg)
	quit(1)
func _initialize() -> void:
	var root:="res://materials/library"
	var f:=FileAccess.open(root.path_join("library.json"),FileAccess.READ)
	if f==null:
		fail("manifest")
		return
	var manifest: Variant=JSON.parse_string(f.get_as_text())
	if not manifest is Dictionary or manifest["materials"].size()!=20:
		fail("catalog")
		return
	var count:=0
	for m: Dictionary in manifest["materials"]:
		var p:=root.path_join(str(m["category"])).path_join(str(m["id"]))
		var descriptor:=FileAccess.open(p.path_join("mips.json"),FileAccess.READ)
		if descriptor==null:
			fail("descriptor")
			return
		var maps: Dictionary=JSON.parse_string(descriptor.get_as_text())
		for kind: String in ["albedo_height","normal_roughness"]:
			var im:=ResourceLoader.load(p.path_join(kind+"_mips.res"),"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
			if im==null or im.get_size()!=Vector2i(1024,1024) or im.get_mipmap_count()!=10 or im.get_format()!=Image.FORMAT_RGBA8:
				fail("resource "+p+" "+kind)
				return
			var data:=im.get_data()
			var ctx:=HashingContext.new()
			ctx.start(HashingContext.HASH_SHA256)
			ctx.update(data)
			if ctx.finish().hex_encode()!=str(maps[kind]["sha256"]):
				fail("hash "+p+" "+kind)
				return
			count+=1
	if count!=40:
		fail("count")
		return
	print("TF_PACKAGED_PBR_OK materials=20 chains=40 levels=440")
	quit(0)
