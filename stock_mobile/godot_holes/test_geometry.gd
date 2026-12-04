extends SceneTree
var ground:StaticBody3D
var field:HeightMapShape3D
var col:CollisionShape3D
func _initialize():call_deferred("run")
func run():
	# Force Godot Physics 3D through project configuration; no Terrain3D.
	field=HeightMapShape3D.new()
	field.map_width=9
	field.map_depth=9
	var data:=PackedFloat32Array()
	data.resize(81)
	data.fill(0)
	data[4*9+4]=NAN
	field.map_data=data
	ground=StaticBody3D.new()
	col=CollisionShape3D.new()
	col.shape=field
	ground.add_child(col)
	root.add_child(ground)
	await physics_frame
	await physics_frame
	var space:=ground.get_world_3d().direct_space_state
	# The first triangle of cell (0,0) contains the hole; the second
	# triangle is finite and must remain collidable.
	var sphere:=SphereShape3D.new()
	sphere.radius=.025
	var checks:Array[Dictionary]=[]
	for p:Vector2 in [Vector2(.2,.2),Vector2(.8,.8),Vector2(2.3,2.4)]:
		var ray:=PhysicsRayQueryParameters3D.create(Vector3(p.x,1,p.y),Vector3(p.x,-1,p.y),1)
		var hit:=space.intersect_ray(ray)
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=sphere
		q.collision_mask=1
		q.transform=Transform3D(Basis.IDENTITY,Vector3(p.x,.01,p.y))
		var overlaps:=space.intersect_shape(q,8)
		checks.append({"ray":not hit.is_empty(),"overlap":not overlaps.is_empty()})
		if not hit.is_empty():
			assert(absf(hit.position.y)<.0001 and hit.normal.distance_to(Vector3.UP)<.0001)
	print("FARE_HOLE_GEOMETRY ",JSON.stringify(checks))
	assert(not checks[0].ray and not checks[0].overlap,"hole must remain empty")
	assert(checks[1].ray and checks[1].overlap,"finite triangle in same cell must survive")
	assert(checks[2].ray and checks[2].overlap,"ordinary ground must survive")
	# Restore hole then reopen it; no geometry cache can preserve stale collision.
	data[40]=0
	field.map_data=data
	await physics_frame
	await physics_frame
	space=ground.get_world_3d().direct_space_state
	var probe:=PhysicsRayQueryParameters3D.create(Vector3(.2,1,.2),Vector3(.2,-1,.2),1)
	assert(not space.intersect_ray(probe).is_empty(),"restored hole")
	data[40]=NAN
	field.map_data=data
	await physics_frame
	await physics_frame
	space=ground.get_world_3d().direct_space_state
	assert(space.intersect_ray(probe).is_empty(),"reopened hole")
	# Also exercise a ray traversing multiple cells.
	var crossing:=PhysicsRayQueryParameters3D.create(Vector3(-2,1,-2),Vector3(2,-1,2),1)
	var crossing_hit:=space.intersect_ray(crossing)
	if not crossing_hit.is_empty():
		assert(crossing_hit.position.is_finite() and crossing_hit.normal.is_finite())
	print("FARE_HOLE_GEOMETRY_PASS")
	ground.queue_free()
	await process_frame
	quit()
