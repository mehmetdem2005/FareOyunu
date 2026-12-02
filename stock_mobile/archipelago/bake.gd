extends SceneTree
const Land=preload("res://archipelago/landscape.gd")
const OUT:="res://archipelago/data"
func _initialize() -> void:
	call_deferred("bake")
func bake() -> void:
	var t:=Terrain3D.new()
	t.material=Terrain3DMaterial.new()
	t.material.world_background=Terrain3DMaterial.NONE
	t.material.max_regions=64
	t.vertex_spacing=Land.SPACING
	t.collision_mode=0
	t.free_editor_textures=false
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	root.add_child(t)
	t.set_camera(camera)
	var pick:=t.get_node_or_null("MouseViewport") as SubViewport
	if pick!=null:
		pick.render_target_update_mode=SubViewport.UPDATE_DISABLED
	t.change_region_size(Land.REGION)
	if t.region_size!=Land.REGION:
		push_error("ARCHIPELAGO_BAKE_FAIL region size")
		quit(1)
		return
	var land: Land=Land.new()
	var lo:=INF
	var hi:=-INF
	var ranges:=PackedFloat32Array()
	ranges.resize(2048)
	for i in range(1024):
		ranges[i*2]=INF
		ranges[i*2+1]=-INF
	for rz in range(4):
		for rx in range(4):
			var reg: Terrain3DRegion=t.data.add_region_blank(Vector2i(rx,rz),false)
			if reg==null:
				quit(1)
				return
			var paint:=PackedInt32Array()
			paint.resize(128*128)
			for pz in range(128):
				for px in range(128):
					var wx: float=rx*128+px+.5
					var wz: float=rz*128+pz+.5
					paint[pz*128+px]=land.control_word(land.material(wx,wz,land.height(wx,wz)))
			var raw:=PackedByteArray()
			var controls:=PackedByteArray()
			raw.resize(512*512*4)
			controls.resize(raw.size())
			for z in range(512):
				for x in range(512):
					var wx: float=(rx*512+x)*Land.SPACING
					var wz: float=(rz*512+z)*Land.SPACING
					var h: float=land.height(wx,wz)
					var p: int=(z*512+x)*4
					raw.encode_float(p,h)
					var exact:=raw.decode_float(p)
					var bi: int=((rz*8+(z>>6))*32+rx*8+(x>>6))*2
					ranges[bi]=minf(ranges[bi],exact)
					ranges[bi+1]=maxf(ranges[bi+1],exact)
					# Paint at 1m cadence, preserving 25cm height samples.
					controls.encode_u32(p,paint[(z>>2)*128+(x>>2)])
					lo=minf(lo,h)
					hi=maxf(hi,h)
			reg.height_map=Image.create_from_data(512,512,false,Image.FORMAT_RF,raw)
			reg.control_map=Image.create_from_data(512,512,false,Image.FORMAT_RF,controls)
			var color:=Image.create(512,512,false,Image.FORMAT_RGBA8)
			color.fill(Color(1,1,1,.5))
			color.generate_mipmaps()
			reg.color_map=color
			reg.calc_height_range()
			reg.modified=true
			print("ARCHIPELAGO_REGION ",rx,",",rz)
	t.data.update_maps(Terrain3DRegion.TYPE_MAX,true,false)
	t.data.calc_height_range(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	t.save_16_bit=false
	t.data.save_directory(OUT)
	var hashes: Dictionary={}
	for file in DirAccess.get_files_at(OUT):
		if file.ends_with(".res"):
			hashes[file]=FileAccess.get_sha256(OUT.path_join(file))
	if hashes.size()!=16 or lo>=0.0 or hi<40.0:
		push_error("ARCHIPELAGO_BAKE_FAIL invalid relief or region count")
		quit(1)
		return
	var mask:=Image.create(512,512,false,Image.FORMAT_RF)
	for z in range(512):
		for x in range(512):
			mask.set_pixel(x,z,Color(land.height(x+.5,z+.5),0,0,1))
	if ResourceSaver.save(mask,"res://archipelago/shore.res")!=OK:
		quit(1)
		return
	var f:=FileAccess.open(OUT.path_join("manifest.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"regions":16,"extent_m":[512,512],"spacing_m":.25,"samples":4194304,"paint_block_samples":4,"no_holes":true,"tight_ranges":Array(ranges),"min":lo,"max":hi,"files":hashes,"seed":120226,"materials":["grass","pine forest","sand","rock","river pebbles","dirt"]}))
	f.close()
	print("ARCHIPELAGO_BAKE_OK ",lo," ",hi)
	quit(0)
