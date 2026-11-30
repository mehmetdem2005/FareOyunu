extends SceneTree
const REGION:=512
const SIDE:=4
const SPACING:=.25
const DIR:="res://mountain_data"
func _initialize() -> void:
	call_deferred("bake")
func bake() -> void:
	var terrain:=Terrain3D.new()
	terrain.material=Terrain3DMaterial.new()
	terrain.material.world_background=Terrain3DMaterial.NONE
	terrain.material.max_regions=64
	terrain.vertex_spacing=SPACING
	terrain.collision_mode=0
	root.add_child(terrain)
	var pick:=terrain.get_node_or_null("MouseViewport") as SubViewport
	if pick!=null:
		pick.render_target_update_mode=SubViewport.UPDATE_DISABLED
	terrain.change_region_size(REGION)
	if terrain.region_size!=REGION:
		push_error("STOCK_MOUNTAIN_FAIL region size")
		quit(1)
		return
	var noise:=FastNoiseLite.new()
	noise.seed=271130
	noise.frequency=.014
	noise.fractal_octaves=5
	var detail:=FastNoiseLite.new()
	detail.seed=271131
	detail.frequency=.055
	detail.fractal_octaves=3
	var min_h:=INF
	var max_h:=-INF
	for rz in range(SIDE):
		for rx in range(SIDE):
			var region: Terrain3DRegion=terrain.data.add_region_blank(Vector2i(rx,rz),false)
			if region==null:
				push_error("STOCK_MOUNTAIN_FAIL region allocate")
				quit(1)
				return
			var raw:=PackedByteArray()
			raw.resize(REGION*REGION*4)
			for z in range(REGION):
				for x in range(REGION):
					var px: float=(rx*REGION+x)*SPACING
					var pz: float=(rz*REGION+z)*SPACING
					var ridge: float=1.0-absf(noise.get_noise_2d(px,pz))
					var mountain: float=95.0*exp(-((px-165.0)*(px-165.0)+(pz-190.0)*(pz-190.0))/18000.0)+70.0*exp(-((px-365.0)*(px-365.0)+(pz-345.0)*(pz-345.0))/13000.0)
					var h: float=mountain+24.0*ridge*ridge+7.0*detail.get_noise_2d(px,pz)+8.0*sin(px*.021)*cos(pz*.016)
					raw.encode_float((z*REGION+x)*4,h)
					min_h=minf(min_h,h)
					max_h=maxf(max_h,h)
			region.height_map=Image.create_from_data(REGION,REGION,false,Image.FORMAT_RF,raw)
			region.calc_height_range()
			region.modified=true
	terrain.data.update_maps(Terrain3DRegion.TYPE_MAX,true,false)
	terrain.data.calc_height_range(true)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	terrain.save_16_bit=false
	terrain.data.save_directory(DIR)
	var files:=DirAccess.get_files_at(DIR)
	var n:=0
	for name in files:
		if name.ends_with(".res"):
			n+=1
	if n!=16 or max_h-min_h<50.0:
		push_error("STOCK_MOUNTAIN_FAIL saved files or relief")
		quit(1)
		return
	var manifest: Dictionary={"seed":271130,"detail_seed":271131,"regions":16,"region_size":REGION,"spacing_m":SPACING,"extent_m":[512.0,512.0],"samples":SIDE*SIDE*REGION*REGION,"height_min_m":min_h,"height_max_m":max_h,"files":{}}
	for name in files:
		if name.ends_with(".res"):
			manifest.files[name]=FileAccess.get_sha256(DIR.path_join(name))
	var out:=FileAccess.open(DIR.path_join("manifest.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	print("STOCK_MOUNTAIN_BAKED ",JSON.stringify(manifest))
	quit()
