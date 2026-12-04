extends SceneTree
const CELL=preload("res://p5_cell.gd")
const PROVIDER=preload("res://p5_provider.gd")
const GATE=preload("res://gameplay/geometry_revision.gd")
const CONTACT=preload("res://gameplay/surface_contact.gd")
var terrain:Terrain3D
var camera:Camera3D
var door:StaticBody3D
var shape:BoxShape3D
var gate=GATE.new()
var contact=CONTACT.new()
var provider=PROVIDER.new()
var heights:PackedFloat32Array
var n:int
var step:float
var terrain_rid:RID
var holes:bool=false
var cached:bool=false
func _initialize():call_deferred("run")
func mark(stage:String):
	print("P5_SHADOW_STAGE ",stage," holes=",holes," p6=",cached)
func run():
	holes="holes" in OS.get_cmdline_user_args()
	cached="p6" in OS.get_cmdline_user_args()
	mark("setup")
	terrain=Terrain3D.new()
	terrain.vertex_spacing=.5
	terrain.collision_mode=0
	terrain.free_editor_textures=false
	camera=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	camera.position=Vector3(4,8,4)
	root.add_child(terrain)
	terrain.set_camera(camera)
	terrain.set_clipmap_target(camera)
	terrain.set_collision_target(camera)
	terrain.material.world_background=0
	terrain.data.add_region_blank(Vector2i.ZERO,true)
	n=terrain.region_size
	step=terrain.vertex_spacing
	var rng:=RandomNumberGenerator.new()
	rng.seed=57120
	for z in range(18):
		for x in range(18):
			terrain.data.set_height(Vector3(x*step,0,z*step),rng.randf_range(-.4,.9))
	if holes:terrain.data.set_control_hole(Vector3(3*step,0,3*step),true)
	var dir:="user://p5_shadow_fixture"
	var baked:Dictionary=terrain.get_collision().call("bake_full_collision_cache",dir)
	assert(baked.ok and baked.count==1)
	var raw:=FileAccess.get_file_as_bytes(dir.path_join(baked.entries[0].file))
	assert(raw.size()==64+(n+1)*(n+1)*4)
	heights=raw.slice(64).to_float32_array()
	# Create obstacle before activating terrain physics. Do not mutate scene tree
	# while a direct-space query loop is in progress.
	door=StaticBody3D.new()
	shape=BoxShape3D.new()
	shape.size=Vector3(.8,.3,.8)
	var col:=CollisionShape3D.new()
	col.shape=shape
	door.add_child(col)
	root.add_child(door)
	door.position=Vector3(1.085,1.2,1.18)
	if cached:terrain.set_meta("fare_p6_cache_dir",dir)
	terrain.collision_mode=3
	assert(int(terrain.get_meta("fare_p6_cache_stats").hits)==(1 if cached else 0))
	await physics_frame
	await physics_frame
	mark("initial_query")
	initial_queries()
	mark("before_move")
	# Mutate at a deferred scene boundary, not in a query callback.
	call_deferred("move_door")
func configure_provider():
	var bounds:Array[AABB]=[AABB(door.position-shape.size*.5,shape.size)]
	assert(not provider.configure(gate,heights,n,step,Vector2.ZERO,terrain_rid,bounds,false))
	assert(provider.configure(gate,heights,n,step,Vector2.ZERO,terrain_rid,bounds,true))
func initial_queries():
	var space:=terrain.get_world_3d().direct_space_state
	var q:=PhysicsRayQueryParameters3D.create(Vector3(3.11,4,3.23),Vector3(3.11,-4,3.23),1)
	var hit:=space.intersect_ray(q)
	assert(not hit.is_empty())
	terrain_rid=hit.rid
	assert(gate.certify(0))
	contact.configure(RID())
	configure_provider()
	contact.shadow_predictor=provider.predict
	var blocked:=Vector3(1.085,1.0,1.18)
	var closed:Dictionary=contact.sample(space,blocked,1.0)
	assert(closed.collider==door)
	assert(provider.predict(blocked,1.0).is_empty())
	mark("grid_queries")
	for z in range(1,16):
		for x in range(1,16):
			var p:=Vector3((x+.17)*step,0,(z+.36)*step)
			var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*4,p-Vector3.UP*4,1)
			var truth:=space.intersect_ray(ray)
			if not truth.is_empty() and truth.position.is_finite():
				contact.sample(space,p,truth.position.y)
	print("P5_SHADOW_INITIAL ",JSON.stringify(contact.diagnostics()))
	assert(contact.shadow_compared>100 and contact.shadow_mismatches==0,str(contact.diagnostics()))
	assert(contact.shadow_fallback>0)
func move_door():
	mark("move_door")
	var old_rev:int=gate.revision
	var token:int=gate.begin_edit()
	door.position.x=6.085
	await physics_frame
	await physics_frame
	mark("moved_queries")
	assert(provider.predict(Vector3(4.085,0,4.18),0).is_empty())
	assert(gate.finish_edit(token) and not gate.certify(old_rev))
	assert(gate.certify(gate.revision))
	assert(provider.predict(Vector3(4.085,0,4.18),0).is_empty())
	configure_provider()
	assert(provider.predict(Vector3(6.085,1,1.18),1.0).is_empty())
	var space:=terrain.get_world_3d().direct_space_state
	var moved:Dictionary=contact.sample(space,Vector3(6.085,1,1.18),1.0)
	assert(moved.collider==door)
	assert(provider.predict(Vector3(4,0,4.18),0).is_empty())
	assert(provider.predict(Vector3(4.085,10,4.18),10).is_empty())
	assert(contact.shadow_mismatches==0)
	print("P5_SHADOW_PROVIDER_PASS ",JSON.stringify(contact.diagnostics()))
	call_deferred("cleanup")
func cleanup():
	mark("cleanup")
	contact.shadow_predictor=Callable()
	provider.invalidate()
	terrain.set_physics_process(false)
	root.remove_child(terrain)
	terrain.free()
	await physics_frame
	door.queue_free()
	await process_frame
	camera.queue_free()
	await process_frame
	mark("finished")
	quit()
