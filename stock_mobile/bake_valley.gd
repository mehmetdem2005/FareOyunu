extends SceneTree
const REGION:=512
const SIDE:=4
const SPACING:=.25
const DIR:="res://valley_data"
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
	noise.frequency=.006
	noise.fractal_octaves=3
	var detail:=FastNoiseLite.new()
	detail.seed=271131
	detail.frequency=.027
	detail.fractal_octaves=2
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
			var colors:=PackedByteArray()
			colors.resize(REGION*REGION*4)
			for z in range(REGION):
				for x in range(REGION):
					var px: float=(rx*REGION+x)*SPACING
					var pz: float=(rz*REGION+z)*SPACING
					# Broad meandering drainage valley, two connected mountain flanks,
					# smooth ridge crests, fan-shaped foothills. Noise is minor detail.
					var center: float=256.0+36.0*sin(pz*.010)+13.0*sin(pz*.021)
					var d: float=px-center
					var left: float=exp(-pow((d+148.0)/83.0,2.0))
					var right: float=exp(-pow((d-154.0)/88.0,2.0))
					var crest: float=0.78+0.22*cos(pz*.017+.4)
					var hill: float=(90.0*left+112.0*right)*crest
					var valley_mask: float=smoothstep(24.0,110.0,absf(d))
					var h: float=5.0+6.0*sin(pz*.008)+hill+valley_mask*(10.0*noise.get_noise_2d(px,pz)+1.4*detail.get_noise_2d(px,pz))
					var trail: float=1.0-smoothstep(1.6,4.2,absf(d-8.0))
					var c: Color=Color(.27,.36,.18).lerp(Color(.47,.44,.39),smoothstep(48.0,95.0,h))
					c=c.lerp(Color(.47,.38,.24),trail*.85)
					c=c.lerp(Color(.36,.43,.24),.14*(noise.get_noise_2d(px,pz)+1.0))
					var idx: int=(z*REGION+x)*4
					raw.encode_float(idx,h)
					colors[idx]=int(c.r*255.0)
					colors[idx+1]=int(c.g*255.0)
					colors[idx+2]=int(c.b*255.0)
					colors[idx+3]=128
					min_h=minf(min_h,h)
					max_h=maxf(max_h,h)
			region.height_map=Image.create_from_data(REGION,REGION,false,Image.FORMAT_RF,raw)
			var cmap:=Image.create_from_data(REGION,REGION,false,Image.FORMAT_RGBA8,colors)
			cmap.generate_mipmaps()
			region.color_map=cmap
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
	var manifest: Dictionary={"layout":"meandering_valley_v2","spawn_m":[280.0,55.0],"seed":271130,"detail_seed":271131,"regions":16,"region_size":REGION,"spacing_m":SPACING,"extent_m":[512.0,512.0],"samples":SIDE*SIDE*REGION*REGION,"height_min_m":min_h,"height_max_m":max_h,"files":{}}
	for name in files:
		if name.ends_with(".res"):
			manifest.files[name]=FileAccess.get_sha256(DIR.path_join(name))
	var out:=FileAccess.open(DIR.path_join("manifest.json"),FileAccess.WRITE)
	out.store_string(JSON.stringify(manifest))
	out.close()
	print("STOCK_VALLEY_BAKED ",JSON.stringify(manifest))
	quit()
