extends SceneTree
var ground:StaticBody3D
var door:StaticBody3D
var holes:bool
func _initialize():call_deferred("run")
func run():
	holes="holes" in OS.get_cmdline_user_args()
	var n:=33
	var heights:=PackedFloat32Array()
	heights.resize(n*n)
	var rng:=RandomNumberGenerator.new()
	rng.seed=57120
	for i in range(heights.size()):heights[i]=rng.randf_range(-.25,.25)
	if holes:heights[16*n+16]=NAN
	var h:=HeightMapShape3D.new()
	h.map_width=n
	h.map_depth=n
	h.map_data=heights
	ground=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=h
	ground.add_child(col)
	root.add_child(ground)
	door=StaticBody3D.new()
	var dc:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.8,.3,.8)
	dc.shape=box
	door.add_child(dc)
	root.add_child(door)
	door.position=Vector3(2.1,.8,2.2)
	await physics_frame
	await physics_frame
	var found:=query_grid()
	print("P5_ENGINE_STAGE initial hits=",found," holes=",holes)
	call_deferred("move_door")
func query_grid()->int:
	var space:=ground.get_world_3d().direct_space_state
	var hits:int=0
	for z in range(-4,4):
		for x in range(-4,4):
			for u:float in [.17,.36,.71,.83]:
				var p:=Vector3(x+u,3,z+.37)
				var q:=PhysicsRayQueryParameters3D.create(p,Vector3(p.x,-3,p.z),1)
				var hit:=space.intersect_ray(q)
				if not hit.is_empty():hits+=1
	return hits
func move_door():
	door.position.x=6.1
	await physics_frame
	await physics_frame
	print("P5_ENGINE_STAGE moved hits=",query_grid()," holes=",holes)
	call_deferred("cleanup")
func cleanup():
	ground.queue_free()
	door.queue_free()
	await process_frame
	await physics_frame
	print("P5_ENGINE_REPRO_PASS holes=",holes)
	quit()
