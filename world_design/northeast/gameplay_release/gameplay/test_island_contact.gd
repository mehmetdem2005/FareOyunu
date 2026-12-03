extends SceneTree
const GEOMETRY=preload("res://gameplay/test_contact_geometry.gd")
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(35):await physics_frame
	var p=w.player;var data=w.terrain.data;var space:PhysicsDirectSpaceState3D=p.get_world_3d().direct_space_state
	p.move_speed=5.0;p.run_speed=10.0 # deliberate physics stress speed
	assert(w.rock_count==932 and w.rock_colliders.size()==932)
	var checked:int=0;var exposed:int=0;var max_error:float=0.0;var candidate:Array[Vector3]=[]
	var all_excluded:Array[RID]=[p.get_rid()]
	for b in w.get_children():
		if b is StaticBody3D:all_excluded.append(b.get_rid())
	var terrain_ray:=PhysicsRayQueryParameters3D.new();terrain_ray.collision_mask=1;terrain_ray.exclude=all_excluded
	var ray:=PhysicsRayQueryParameters3D.new();ray.collision_mask=1;ray.exclude=[p.get_rid()]
	for i in range(w.rock_count):
		var tx:Transform3D=w.rock_transforms[i];var body:StaticBody3D=w.rock_colliders[i];var mesh:Mesh=w.rock_meshes[w.rock_variants[i]]
		assert(body.get_child_count()==1 and body.get_child(0).shape is ConcavePolygonShape3D)
		var mesh_top:float=GEOMETRY.top_at(mesh,tx,Vector2(tx.origin.x,tx.origin.z));assert(is_finite(mesh_top))
		var point:=Vector3(tx.origin.x,mesh_top,tx.origin.z)
		terrain_ray.from=point+Vector3(.017,10,.031);terrain_ray.to=point+Vector3(.017,-10,.031)
		var ground:=space.intersect_ray(terrain_ray)
		assert(not ground.is_empty(),"Terrain coverage missing near "+str(point))
		checked+=1
		if mesh_top<ground.position.y+.02:continue
		exposed+=1
		ray.from=point+Vector3.UP*10;ray.to=point-Vector3.UP*2
		var hit:=space.intersect_ray(ray);assert(not hit.is_empty() and hit.position.y>=mesh_top-.003)
		if hit.collider==body:
			max_error=maxf(max_error,absf(hit.position.y-mesh_top))
			if hit.normal.y>.90 and tx.basis.x.length()>1.3 and mesh_top-ground.position.y>.35:candidate.append(point)
	print("COUNTS ",checked," ",exposed," ",max_error," ",candidate.size());assert(checked==932 and exposed>800 and max_error<.003 and candidate.size()>=3)
	print("ISLAND_ROCK_GEOMETRY_PASS count=",checked," exposed=",exposed," exact_max_error=",max_error," candidates=",candidate.size())
	# Drop onto multiple real rock tops and verify the visual uses the rock, not the dirt below.
	var tested:int=0
	for point:Vector3 in candidate:
		if tested==8:break
		p.touch.stick=Vector2.ZERO;p.global_position=point+Vector3.UP*1.1;p.velocity=Vector3.ZERO;p.camera_ready=false;p.motor.reset()
		for i in range(65):await physics_frame
		if not p.is_on_floor() or p.global_position.y<point.y-.15:continue
		var gap:float=p.measured_paw_gap();var body_gap:float=p.measured_body_gap()
		assert(gap>-.03 and gap<.075 and body_gap>-.03)
		assert(p.surface_at(p.global_position)=="stone")
		tested+=1;print("ROCK_TOP_CONTACT ",tested," gap=",gap," body_gap=",body_gap)
	assert(tested>=3)
	# Sweep walk/run across a large sample of varying real ground. No teleport of mesh through ground.
	var grounded_frames:int=0;var min_gap:float=INF;var max_gap:float=-INF;var min_body:float=INF
	for start:Vector3 in [Vector3(650,0,810),Vector3(670,0,896),Vector3(915,0,300)]:
		start.y=data.get_height(start)+.25
		p.global_position=start;p.velocity=Vector3.ZERO;p.camera_ready=false;p.motor.reset()
		for i in range(30):await physics_frame
		for direction:Vector2 in [Vector2(0,-1),Vector2(1,0),Vector2(0,1),Vector2(-1,0)]:
			p.touch.stick=direction;p.touch.sprint=true
			for i in range(90):
				await physics_frame
				if p.is_on_floor():
					var g:float=p.measured_paw_gap();var b:float=p.measured_body_gap()
					if is_finite(g) and is_finite(b):
						grounded_frames+=1
						if (g<min_gap and g<-.04) or (g>max_gap and g>.16) or (b<min_body and b<-.035):
							print("CONTACT_OUTLIER pos=",p.global_position," lift=",p.visual_lift," g=",g," b=",b," direction=",direction," normal=",p.get_floor_normal())
						min_gap=minf(min_gap,g);max_gap=maxf(max_gap,g);min_body=minf(min_body,b)
			p.touch.stick=Vector2.ZERO
			for i in range(12):await physics_frame
	print("CONTACT_RAW ",grounded_frames," ",min_gap," ",max_gap," ",min_body)
	assert(grounded_frames>850 and min_gap>-.04 and min_body>-.035 and max_gap<.16)
	print("ISLAND_CONTACT_PASS rock_tops=",tested," grounded_frames=",grounded_frames," paw_min=",min_gap," paw_max=",max_gap," body_min=",min_body)
	w.queue_free();await process_frame;quit()
