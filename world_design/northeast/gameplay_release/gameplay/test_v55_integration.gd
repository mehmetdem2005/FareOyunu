extends SceneTree
const G=preload("res://gameplay/gait_clock.gd")
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(70):await physics_frame
	var p=w.player;var vegetation=w.vegetation
	assert(w.camera.far==1850.0 and w.terrain.get_camera()==w.camera)
	assert(w.terrain.get_clipmap_target()==p and w.terrain.get_collision_target()==p)
	assert(vegetation.total_count==103180 and vegetation.grass_count==96159 and vegetation.shrub_count==7021)
	assert(vegetation.loaded.size()>9 and vegetation.loaded.size()<150)
	assert(w.tree_site_count==400 and w.tree_variant_count==16 and w.distant_batches.size()<w.distant_tree_groups)
	var tiers:Array=[];var distant:int=0
	for g:Dictionary in w.groups:
		if g.has("batch"):
			assert(int(g.near.visible)+int(g.far.visible)+int(g.tier==2)==1)
			if g.tier==2:distant+=1
			tiers.append(g.tier)
	assert(distant>200)
	var target_before:Vector3=w.terrain.get_clipmap_target_position()
	var loaded_before:Array=vegetation.loaded.keys();var built_before:int=vegetation.built_count
	# Rotate camera without moving actor. Residency and LOD selection may not follow yaw.
	for i in range(8):
		p.touch.look_delta=Vector2(140,0)
		for j in range(12):await physics_frame
		w.refresh_lod()
		var t:Array=[]
		for g:Dictionary in w.groups:
			if g.has("batch"):t.append(g.tier)
		assert(t==tiers)
	assert(w.terrain.get_clipmap_target_position().distance_to(target_before)<.2)
	assert(vegetation.loaded.size()>=loaded_before.size() and vegetation.built_count>=built_before)
	p.touch.stick=Vector2(0,-1);p.touch.sprint=false
	var d0:float=p.gait.traveled;var ev0:int=p.gait_event_count
	for i in range(120):await physics_frame
	var walking:float=p.gait.traveled-d0
	print("WALK_RAW ",walking," events=",p.gait_event_count," audio=",p.gait_audio_count," floor=",p.is_on_floor()," pos=",p.global_position)
	assert(walking>1.7 and walking<2.5 and p.gait_event_count>ev0)
	assert(p.gait_event_count==p.gait_audio_count)
	p.touch.sprint=true;d0=p.gait.traveled
	for i in range(120):await physics_frame
	var running:float=p.gait.traveled-d0
	print("RUN_RAW ",running," events=",p.gait_event_count," audio=",p.gait_audio_count)
	assert(running>walking*1.5 and running<4.1)
	assert(p.gait_event_count==p.gait_audio_count and p.is_on_floor())
	p.touch.stick=Vector2.ZERO
	for i in range(20):await physics_frame
	var stopped:int=p.gait_event_count
	for i in range(40):await physics_frame
	assert(p.gait_event_count==stopped and absf(p.measured_paw_gap())<.075)
	var max_triangle_count:int=0;var visible_plant_instances:int=0
	for key in vegetation.loaded:
		for g:Dictionary in vegetation.loaded[key].groups:
			if not g.node.visible:continue
			var mm:MultiMesh=g.node.multimesh;var m:Mesh=mm.mesh;var tri:int=0
			for j in range(m.get_surface_count()):tri+=m.surface_get_arrays(j)[Mesh.ARRAY_INDEX].size()/3
			max_triangle_count+=tri*mm.instance_count;visible_plant_instances+=mm.instance_count
	print("V56_ISLAND_PASS walk_2s=",walking," run_2s=",running," events=",p.gait_event_count," audio=",p.gait_audio_count," distant_groups=",distant," loaded_cells=",vegetation.loaded.size()," visible_resident_plants=",visible_plant_instances," pre_frustum_triangles=",max_triangle_count)
	w.queue_free();await process_frame;quit()
