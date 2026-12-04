extends Node3D
const MOUSE=preload("res://gameplay/trex/actor.gd")
const TREX_ASSET=preload("res://gameplay/trex/model.gd")
var trex_npcs:Array[CharacterBody3D]=[]
const TREE_KEEP_EVERY:int=5
const FUN_PROFILE:bool=false
const TOUCH=preload("res://gameplay/touch.gd")
const TARGET=preload("res://gameplay/target.gd")
const ROCK_SHADER=preload("res://gameplay/rock.gdshader")
const GROUNDING=preload("res://gameplay/tree_grounding.gd")
const ROCK_GEOMETRY=preload("res://gameplay/rock_geometry.gd")
const VISIBILITY=preload("res://gameplay/visibility_policy.gd")
const VEGETATION=preload("res://gameplay/vegetation_stream.gd")
const TREES=preload("res://gameplay/tree_batches.gd")
var distant_batches:Dictionary={}
var tree_site_count:int=0
var tree_variant_count:int=0
var vegetation:Node3D
var distant_tree_groups:int=0
var rock_colliders:Array[StaticBody3D]=[]
var rock_transforms:Array[Transform3D]=[]
var rock_variants:Array[int]=[]
var rock_meshes:Array[Mesh]=[]
const GPU_WATCH=preload("res://gameplay/gpu_watch.gd")
const OCCLUSION=preload("res://gameplay/terrain_occlusion.gd")
var terrain_occluder:OccluderInstance3D
var occlusion_available:bool=false
const TEXTURE_MODE=preload("res://gameplay/runtime_textures.gd")
var texture_root:String=TEXTURE_MODE.RAW_ROOT
const PBR_MODE=preload("res://gameplay/pbr_mode.gd")
var pbr_mode=PBR_MODE.new()
var gpu_watch:Node
var diag_lod_us:int=0
var diag_lod_updates:int=0
var diag_lod_peak_us:int=0
var diag_lod_switches:int=0
var diag_lod_scans:int=0
var diag_audio_us:int=0
var diag_audio_ticks:int=0
var tree_footprints:Array[Vector3]=[]
var grounded_tree_groups:int=0
var relocated_rocks:int=0
const SCATTER_SEED:int=940723
@export var tree_near:float=TREES.NEAR
@export var tree_far:float=TREES.MID
@export var rock_far:float=VISIBILITY.ROCK_FAR
var terrain:Terrain3D
var player:CharacterBody3D
var camera:Camera3D
var groups:Array[Dictionary]=[]
var tree_count:int=0
var rock_count:int=0
var hud:Label
var timer:float=0
var lod_skip_distance:=1.0
var last_lod_pos:=Vector3(INF,INF,INF)
var terrain_scene:Node3D
var nature_wind:AudioStreamPlayer
var nature_birds:AudioStreamPlayer
var music:AudioStreamPlayer
const RECORDED="res://gameplay/audio/recorded/"
func _ready():
	if not TREX_ASSET.prepare():
		var missing:=Label.new();missing.text="T-Rex GLB veya run/idle/roar animasyonu eksik. Orijinal modeli kur.";add_child(missing);set_process(false);return
	if FUN_PROFILE:
		gpu_watch=GPU_WATCH.new();add_child(gpu_watch);gpu_watch.world_ref=self
	for bus in [&"Nature",&"Foley",&"Music"]:
		if AudioServer.get_bus_index(bus)<0:
			AudioServer.add_bus();AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
	# Limit summed peaks; keep recorded sample gains independent of camera distance.
	var has_limiter:=false
	for i in range(AudioServer.get_bus_effect_count(0)):
		if AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter:has_limiter=true
	if not has_limiter:
		var limiter:=AudioEffectHardLimiter.new();limiter.ceiling_db=-1.0;limiter.release=.10;AudioServer.add_bus_effect(0,limiter)
	texture_root=TEXTURE_MODE.select_root()
	terrain_scene=load(TEXTURE_MODE.scene_path(texture_root)).instantiate()
	# Runtime owns immutable texture arrays; editor scene retains sources for painting.
	terrain_scene.get_node("Terrain3D").free_editor_textures=true
	var native_candidate:Node=terrain_scene.get_node("Terrain3D")
	if native_candidate.has_method("set_native_profiler_enabled"):
		native_candidate.call("set_native_profiler_enabled",FUN_PROFILE and not FileAccess.file_exists("user://fare_native_profiler_off"))
	# Preview cameras must never compete with the actual game camera.
	for name in ["Kusbakisi","FareGozu"]:
		var preview=terrain_scene.get_node_or_null(name)
		if preview:terrain_scene.remove_child(preview);preview.free()
	add_child(terrain_scene)
	terrain=terrain_scene.get_node("Terrain3D");terrain.collision_mode=3
	terrain.material.shader_override=load("res://gameplay/terrain_pbr.gdshader")
	terrain.material.shader_override_enabled=true
	terrain.material.set_shader_param("pbr_enabled",false)
	var world=WorldEnvironment.new();var env=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.60,.71,.78);env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color(.79,.83,.89);env.ambient_light_energy=.57;world.environment=env;add_child(world)
	var sun=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-48,-35,0);sun.light_energy=.95;sun.shadow_enabled=false;add_child(sun)
	var canvas=CanvasLayer.new();add_child(canvas);var ui=Control.new();ui.set_script(TOUCH);canvas.add_child(ui);ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud=Label.new();canvas.add_child(hud);hud.position=Vector2(15,8);hud.add_theme_font_size_override("font_size",18);hud.add_theme_color_override("font_color",Color.WHITE);hud.add_theme_color_override("font_shadow_color",Color.BLACK)
	player=CharacterBody3D.new();player.set_script(MOUSE);player.terrain=terrain;player.touch=ui;add_child(player)
	camera=Camera3D.new();camera.fov=72;camera.near=.3;camera.far=VISIBILITY.TERRAIN_FAR;add_child(camera);camera.make_current();player.cam=camera;terrain.set_camera(camera);terrain.set_clipmap_target(player);terrain.set_collision_target(player);terrain.cull_margin=4.0
	var spawn=Vector3(650,0,810);spawn.y=terrain.data.get_height(spawn)+.15;player.global_position=spawn;player.spawn=spawn
	camera.global_position=spawn+Vector3.UP*MOUSE.CAMERA_AIM_HEIGHT+MOUSE.CAMERA_BOOM.rotated(Vector3.RIGHT,MOUSE.CAMERA_DEFAULT_PITCH);camera.look_at(spawn+Vector3.UP*MOUSE.CAMERA_AIM_HEIGHT)
	if not build_scatter():
		get_tree().paused=true
		hud.text="Dünya verisi okunamadı: tree_ground.bin / scatter"
		return
	# Fun build: skip costly dense grass/shrub streaming; terrain textures unchanged.
	# The current island has only static world support colliders.
	player.static_contact_cache_enabled=true
	terrain.data.height_maps_changed.connect(player.invalidate_contact_cache)
	terrain.data.control_maps_changed.connect(player.invalidate_contact_cache)
	terrain.data.region_map_changed.connect(player.invalidate_contact_cache)
	# Randomized, separated births, outside immediate player view when possible.
	var rng:=RandomNumberGenerator.new();rng.randomize()
	for i in range(5):
		for attempt in range(100):
			var angle:=rng.randf_range(0.0,TAU)
			var radius:float=sqrt(rng.randf_range(100.0*100.0,330.0*330.0)) if i>0 else rng.randf_range(75.0,110.0)
			var p:Vector3=spawn+Vector3(cos(angle),0,sin(angle))*radius
			var h:float=terrain.data.get_height(p)
			if not is_finite(h):continue
			var safe:=true
			for d:Vector3 in [Vector3(3,0,0),Vector3(-3,0,0),Vector3(0,0,3),Vector3(0,0,-3)]:
				var nh:float=terrain.data.get_height(p+d)
				if not is_finite(nh) or absf(nh-h)>1.6:safe=false;break
			if not safe:continue
			p.y=h+.06
			for other:CharacterBody3D in trex_npcs:
				if other.global_position.distance_to(p)<90.0:safe=false;break
			if not safe or overlaps_root(p,4.0):continue
			var npc:CharacterBody3D=CharacterBody3D.new()
			npc.set_script(MOUSE);npc.terrain=terrain;npc.is_npc=true;npc.target=player;npc.npc_slot=i
			npc.spawn=p;npc.position=p;npc.rotation.y=rng.randf_range(0.0,TAU)
			add_child(npc);trex_npcs.append(npc)
			break
	nature_wind=recorded_loop("wind",-12,&"Nature")
	nature_birds=recorded_loop("birds",-14,&"Nature")
	music=recorded_loop("ambient_music",-10,&"Music")
	refresh_lod()
	pbr_mode.terrain_material=terrain.material
	pbr_mode.register_tree(self)
	if is_instance_valid(vegetation):
		for mesh in vegetation.near_meshes+vegetation.far_meshes:pbr_mode.register_mesh(mesh)
	for g:Dictionary in groups:
		if g.has("base_source"):pbr_mode.register_mesh(g.base_source)
	ui.pbr_changed.connect(set_pbr_enabled)
	set_pbr_enabled(false)
	ui.pbr_enabled=false;ui.queue_redraw()
	ui.occlusion_changed.connect(set_occlusion_enabled)
	build_terrain_occluder()
	if is_instance_valid(gpu_watch):
		gpu_watch.texture_mode=texture_root
		gpu_watch.start(player)
	set_occlusion_enabled(occlusion_available)
	print("PBR_AB_READY materials=",pbr_mode.materials.size())
	print("GROUNDED_TREE_GROUPS ",grounded_tree_groups," relocated_rocks=",relocated_rocks)
	print("GAME_READY trees=",tree_count," rocks=",rock_count," chunks=",groups.size()," spawn=",spawn," full_collision=",terrain.collision_mode)
func build_terrain_occluder():
	var started:int=Time.get_ticks_msec()
	var proxy=OCCLUSION.build(OCCLUSION.block_minima(terrain))
	if proxy==null:
		print("OCCLUSION_UNAVAILABLE no safe terrain proxy")
		return
	terrain_occluder=OccluderInstance3D.new();terrain_occluder.name="TerrainOccluder";terrain_occluder.occluder=proxy;add_child(terrain_occluder)
	occlusion_available=RenderingServer.get_current_rendering_method() in ["mobile","forward_plus"]
	for node in player.find_children("*","GeometryInstance3D",true,false):node.ignore_occlusion_culling=true
	terrain.data.height_maps_changed.connect(invalidate_occluder)
	terrain.data.control_maps_changed.connect(invalidate_occluder)
	terrain.data.region_map_changed.connect(invalidate_occluder)
	print("OCCLUSION_PROXY triangles=",proxy.indices.size()/3," build_ms=",Time.get_ticks_msec()-started)
func invalidate_occluder():
	occlusion_available=false
	set_occlusion_enabled(false)
	if is_instance_valid(terrain_occluder):terrain_occluder.hide()
func set_occlusion_enabled(value:bool):
	var actual:bool=value and occlusion_available
	get_viewport().use_occlusion_culling=actual
	player.touch.occlusion_enabled=actual;player.touch.queue_redraw()
	if is_instance_valid(gpu_watch):gpu_watch.set_occlusion_mode(actual)
	print("OCCLUSION_MODE ",actual)
func set_pbr_enabled(value:bool):
	pbr_mode.set_enabled(value)
	if is_instance_valid(gpu_watch):gpu_watch.set_pbr_mode(value)
	print("PBR_AB_MODE ", "PBR" if value else "ALBEDO")
func recorded_loop(filename:String,db:float,bus:StringName)->AudioStreamPlayer:
	var a=AudioStreamPlayer.new();a.bus=bus;a.volume_db=db;add_child(a)
	var st=AudioStreamOggVorbis.load_from_file(RECORDED+filename+".ogg")
	if st:
		st.loop=true;a.stream=st;a.play()
	else:push_error("Recorded audio missing: "+filename)
	return a
func _process(dt):
	if not is_instance_valid(player) or not is_instance_valid(hud):return
	timer+=dt
	if is_instance_valid(player) and is_instance_valid(nature_wind) and is_instance_valid(nature_birds):
		var audio_started:=Time.get_ticks_usec()
		var exposed:float=smoothstep(25.0,115.0,player.position.y)
		nature_wind.volume_db=lerpf(nature_wind.volume_db,lerpf(-12.0,-9.0,exposed),1.0-exp(-dt*1.0))
		nature_birds.volume_db=lerpf(nature_birds.volume_db,lerpf(-14.0,-20.0,exposed),1.0-exp(-dt*1.0))
		diag_audio_us+=Time.get_ticks_usec()-audio_started;diag_audio_ticks+=1
	if timer>.25:
		timer=0
		if not last_lod_pos.is_finite() or Vector2(player.global_position.x-last_lod_pos.x,player.global_position.z-last_lod_pos.z).length_squared()>=lod_skip_distance*lod_skip_distance:refresh_lod()
		hud.text="T-Rex V4 | FPS %d | NPC %d | %s"%[Engine.get_frames_per_second(),trex_npcs.size(),gpu_watch.status_text if is_instance_valid(gpu_watch) else ""]
func refresh_lod():
	if not is_instance_valid(player):return
	var started:=Time.get_ticks_usec()
	last_lod_pos=player.global_position
	lod_skip_distance=INF
	var dirty:Dictionary={}
	for g:Dictionary in groups:
		diag_lod_scans+=1
		var dist:float=VISIBILITY.range_to_box(player.global_position,g.bounds)
		if g.has("batch"):
			var tier:int=VISIBILITY.tier(dist,g.tier,tree_near,tree_far,VISIBILITY.TERRAIN_FAR)
			var margin:=absf(dist-TREES.ROOT_RANGE)
			var hysteresis:float=VISIBILITY.HYSTERESIS
			# Distance to an AABB changes by at most the player's displacement.
			for boundary:float in [tree_near,tree_far,VISIBILITY.TERRAIN_FAR]:
				var gap:=absf(dist-boundary)
				margin=minf(margin,minf(gap,absf(gap-hysteresis)))
			lod_skip_distance=minf(lod_skip_distance,margin)
			g.roots.visible=dist<TREES.ROOT_RANGE
			if tier==g.tier:continue
			diag_lod_switches+=1
			g.near.visible=tier==0;g.far.visible=tier==1;g.base.visible=tier==0
			if tier==2 or g.tier==2:dirty[g.batch]=true
			g.tier=tier
		else:
			lod_skip_distance=minf(lod_skip_distance,absf(dist-rock_far))
			g.near.visible=dist<rock_far
	lod_skip_distance=maxf(1.0,lod_skip_distance)
	for k in dirty:TREES.apply_batch(distant_batches[k])
	var duration:=Time.get_ticks_usec()-started
	diag_lod_us+=duration;diag_lod_peak_us=maxi(diag_lod_peak_us,duration);diag_lod_updates+=1
func diagnostic_world()->Dictionary:
	var data:Dictionary={"tree_count":tree_count,"rock_count":rock_count,"scatter_groups":groups.size(),"distant_batches":distant_batches.size(),"lod_updates":diag_lod_updates,"lod_mean_us":float(diag_lod_us)/maxi(diag_lod_updates,1),"lod_peak_us":diag_lod_peak_us,"collision_mode":terrain.collision_mode,"camera_far_m":camera.far,"vegetation":vegetation.diagnostic_streaming() if is_instance_valid(vegetation) else {}}
	var native:Dictionary={"status":"unavailable","note":"existing native metadata only; no new native timing instrumentation"}
	for key:String in ["stock_native_stats","mobile_collision_cache_stats"]:
		if terrain.has_meta(key):native[key]=terrain.get_meta(key).duplicate(true);native.status="counters_available"
	if terrain.has_method("get_native_profiler_snapshot"):
		var godot_before:=Time.get_ticks_usec()
		var native_snapshot:Dictionary=terrain.call("get_native_profiler_snapshot")
		native["clock_bridge"]={"godot_before_us":godot_before,"godot_after_us":Time.get_ticks_usec()}
		native["cpp_profiler"]=native_snapshot
		native["status"]="native_profiler_available"
	data["native"]=native
	data["visibility"]={"group_scans":diag_lod_scans,"tier_switches":diag_lod_switches,"skip_distance":lod_skip_distance if is_finite(lod_skip_distance) else null}
	data["audio_control_mean_us"]=float(diag_audio_us)/maxi(diag_audio_ticks,1)
	diag_lod_us=0;diag_lod_peak_us=0;diag_lod_updates=0;diag_lod_switches=0;diag_lod_scans=0;diag_audio_us=0;diag_audio_ticks=0
	return data
func multi(mesh:Mesh,trans:Array)->MultiMeshInstance3D:
	var mm=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=trans.size()
	var bounds:AABB;var first:bool=true
	for i in range(trans.size()):
		var tx:Transform3D=trans[i];mm.set_instance_transform(i,tx)
		var aabb:AABB=tx*mesh.get_aabb();bounds=aabb if first else bounds.merge(aabb);first=false
	mm.custom_aabb=bounds.grow(.1)
	var n=MultiMeshInstance3D.new();n.multimesh=mm;n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(n);return n
func build_scatter()->bool:
	var doc=GLTFDocument.new();var state=GLTFState.new();var err=doc.append_from_file("res://gameplay/assets/pine_seed_variants.glb",state)
	if err!=OK:push_error("Tree GLB failed "+str(err));return false
	var tree_scene=doc.generate_scene(state);var variants={}
	for node in tree_scene.find_children("*","MeshInstance3D",true,false):variants[str(node.name)]=node.mesh
	if variants.size()!=32:push_error("Tree variants expected 32 got "+str(variants.keys()));tree_scene.free();return false
	tree_scene.free()
	var fitted_variants:Dictionary={}
	for k in variants:fitted_variants[k]=GROUNDING.tree_mesh(variants[k],str(k).ends_with("LOD0"))
	var distant_variants:Array[Mesh]=[]
	for i in range(16):
		var proxy:Mesh=load("res://gameplay/assets/vegetation/pine_%d_hlod.res"%i)
		var source:Mesh=fitted_variants["Pine_%d_LOD1"%i]
		assert(proxy!=null and proxy.get_surface_count()==source.get_surface_count())
		for j in range(proxy.get_surface_count()):proxy.surface_set_material(j,source.surface_get_material(j))
		distant_variants.append(proxy)
	var rocks:Array[Mesh]=[]
	var rock_shapes:Array[ConcavePolygonShape3D]=[]
	for i in range(6):
		var mesh:Mesh=make_rock(i)
		rocks.append(mesh);rock_shapes.append(ROCK_GEOMETRY.collision_for(mesh))
	rock_meshes=rocks
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/assets/scatter.json"));var tree_groups={};var rock_groups={}
	assert(int(data.seed)==SCATTER_SEED)
	var unique_seeds:Dictionary={};var unique_variants:Dictionary={}
	for site:Dictionary in data.tree_sites:
		unique_seeds[int(site.seed)]=true;unique_variants[int(site.variant)]=true
	tree_site_count=unique_seeds.size();tree_variant_count=unique_variants.size()
	assert(tree_site_count==400 and tree_variant_count==16)
	var ground_file:=FileAccess.open("res://gameplay/assets/tree_ground.bin",FileAccess.READ)
	if ground_file==null or ground_file.get_length()<4 or ground_file.get_32()!=data.trees.size():
		push_error("Invalid tree ground header")
		return false
	var expected_sizes:Dictionary={}
	for variant in range(16):
		var source:Mesh=variants["Pine_%d_LOD0"%variant]
		expected_sizes[variant]=Vector2i(GROUNDING.root_surface(source)[Mesh.ARRAY_VERTEX].size(),GROUNDING.base_surface(source)[Mesh.ARRAY_VERTEX].size())
	var tree_ground:Dictionary={};var base_ground:Dictionary={}
	var record_index:=0
	# World geometry is immutable; stable IDs/seed permit later delta persistence.
	for a in data.trees:
		var sizes:Vector2i=expected_sizes[int(a[3])]
		if ground_file.get_length()-ground_file.get_position()<12+4*(sizes.x+sizes.y):
			push_error("Truncated tree ground record")
			return false
		var pos:=Vector3(a[0],ground_file.get_float(),a[2])
		var count:int=ground_file.get_32()
		if count!=sizes.x:
			push_error("Invalid root vertex count")
			return false
		var row:=ground_file.get_buffer(4*count).to_float32_array()
		var base_count:int=ground_file.get_32()
		if base_count!=sizes.y:
			push_error("Invalid collar vertex count")
			return false
		var base_row:=ground_file.get_buffer(4*base_count).to_float32_array()
		record_index+=1
		if record_index%TREE_KEEP_EVERY!=0:continue
		var key:=Vector3i(floori(pos.x/64),floori(pos.z/64),int(a[3]));var scale_factor:float=a[4]
		var local_basis:=Basis(Vector3.UP,a[5]).scaled(Vector3.ONE*scale_factor);var tx:=Transform3D(local_basis,pos)
		var radius:float=GROUNDING.footprint(variants["Pine_%d_LOD0"%key.z])*scale_factor
		tree_footprints.append(Vector3(pos.x,radius,pos.z))
		if not tree_groups.has(key):tree_groups[key]=[];tree_ground[key]=[];base_ground[key]=[]
		tree_groups[key].append(tx);tree_ground[key].append(row);base_ground[key].append(base_row);tree_count+=1
		add_trunk_collider(pos+Vector3.UP*scale_factor*1.17,scale_factor*.22,scale_factor*2.7)
	if ground_file.get_position()!=ground_file.get_length():
		push_error("Trailing tree ground data")
		return false
	ground_file.close()
	for a in data.rocks:
		var pos:=Vector3(a[0],0,a[2]);var scale_factor:float=a[4];var mesh:Mesh=rocks[int(a[3])]
		var rock_radius:float=maxf(mesh.get_aabb().size.x,mesh.get_aabb().size.z)*.5*scale_factor
		if overlaps_root(pos,rock_radius):
			var found:=false
			for ring in range(1,9):
				for sector in range(12):
					var angle:float=a[5]+sector*TAU/12.0
					var candidate:=pos+Vector3(cos(angle),0,sin(angle))*ring*4.0
					var h:float=terrain.data.get_height(candidate)
					var n:Vector3=terrain.data.get_normal(candidate)
					if is_finite(h) and h>3.0 and n.y>.74 and not overlaps_root(candidate,rock_radius):
						pos=candidate;found=true;relocated_rocks+=1;break
				if found:break
			if not found:continue
		pos.y=terrain.data.get_height(pos)
		var lowest:=pos.y
		for i in range(8):
			var angle:=i*TAU/8.0
			var h:float=terrain.data.get_height(pos+Vector3(cos(angle),0,sin(angle))*rock_radius*.65)
			if is_finite(h):lowest=minf(lowest,h)
		pos.y=lerpf(pos.y,lowest,.65)-mesh.get_aabb().position.y*scale_factor-scale_factor*.32
		var key:=Vector3i(floori(pos.x/64),floori(pos.z/64),int(a[3]));var local_basis:=Basis(Vector3.UP,a[5]).scaled(Vector3.ONE*scale_factor);var tx:=Transform3D(local_basis,pos)
		if not rock_groups.has(key):rock_groups[key]=[]
		rock_groups[key].append(tx);rock_count+=1
		rock_colliders.append(ROCK_GEOMETRY.add_instance(self,rock_shapes[int(a[3])],tx))
		rock_transforms.append(tx);rock_variants.append(int(a[3]))
	for key in tree_groups:
		var center:=Vector3(key.x*64+32,0,key.y*64+32)
		var near=multi(fitted_variants["Pine_%d_LOD0"%key.z],tree_groups[key]);var far=multi(fitted_variants["Pine_%d_LOD1"%key.z],tree_groups[key])
		var roots:=MeshInstance3D.new();roots.mesh=GROUNDING.fit_roots(variants["Pine_%d_LOD0"%key.z],tree_groups[key],tree_ground[key],center)
		assert(roots.mesh!=null);roots.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(roots);roots.position=center;grounded_tree_groups+=1
		var base:=MeshInstance3D.new();base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(base);base.position=center;base.visible=false
		base.mesh=GROUNDING.fit_base(variants["Pine_%d_LOD0"%key.z],tree_groups[key],base_ground[key],center)
		var batch_key:=TREES.key(center,key.z)
		var group:Dictionary={"center":center,"near":near,"far":far,"batch":batch_key,"roots":roots,"base":base,"bounds":TREES.trunk_bounds(tree_groups[key]),"transforms":tree_groups[key],"tier":-1}
		groups.append(group);distant_tree_groups+=1
		if not distant_batches.has(batch_key):distant_batches[batch_key]={"groups":[],"all":[]}
		distant_batches[batch_key].groups.append(group);distant_batches[batch_key].all.append_array(tree_groups[key])
	for batch_key in distant_batches:
		var batch:Dictionary=distant_batches[batch_key]
		batch.node=multi(distant_variants[batch_key.z],batch.all)
		batch.node.multimesh.visible_instance_count=0;batch.node.visible=false
	print("TREE_BATCHES_PASS sites=",tree_site_count," variants=",tree_variant_count," source_groups=",distant_tree_groups," far_batches=",distant_batches.size())
	for key in rock_groups:
		var n=multi(rocks[key.z],rock_groups[key]);groups.append({"center":Vector3(key.x*64+32,0,key.y*64+32),"near":n,"bounds":n.multimesh.custom_aabb})
	return true
func overlaps_root(pos:Vector3,radius:float)->bool:
	for f in tree_footprints:
		if Vector2(pos.x-f.x,pos.z-f.z).length_squared()<pow(f.y+radius+.3,2):return true
	return false
func add_trunk_collider(pos:Vector3,radius:float,height:float):
	var b:=StaticBody3D.new();b.collision_layer=1;b.collision_mask=0;add_child(b);b.position=pos
	var c:=CollisionShape3D.new();var s:=CylinderShape3D.new();s.radius=radius;s.height=height;c.shape=s;b.add_child(c)
func make_rock(seed:int)->Mesh:
	var rock: ArrayMesh=ROCK_GEOMETRY.make(seed)
	var mat=ShaderMaterial.new();mat.shader=ROCK_SHADER;var names=["04_rock_face_03","19_rock_face","20_cliff_side","21_aerial_rocks_02","23_mossy_rock","03_rock_ground"];var prefix=texture_root+names[seed]
	mat.set_shader_parameter("color_ao",load(prefix+"_albedo.res"));mat.set_shader_parameter("normal_rough",load(prefix+"_normal.res"));rock.surface_set_material(0,mat);return rock
