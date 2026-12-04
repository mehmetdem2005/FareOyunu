extends SceneTree
func _initialize():call_deferred("run")
func run():
	var terrain:=Terrain3D.new()
	assert(terrain.has_method("get_native_profiler_snapshot"))
	terrain.call("set_native_profiler_enabled",true)
	terrain.collision_mode=Terrain3DCollision.DYNAMIC_GAME
	terrain.vertex_spacing=.5
	terrain.mesh_size=32
	terrain.mesh_lods=3
	# The synthetic test uses unsaved assets, not the production asset resource.
	terrain.free_editor_textures=false
	var camera:=Camera3D.new()
	root.add_child(camera);camera.current=true
	camera.position=Vector3(16,8,16)
	root.add_child(terrain)
	terrain.set_camera(camera)
	terrain.set_clipmap_target(camera)
	terrain.set_collision_target(camera)
	terrain.data.add_region_blank(Vector2i.ZERO,true)
	for i in range(12):
		camera.position=Vector3(16+i*2,8,16)
		terrain.snap()
		var h:float=terrain.data.get_height(Vector3(16+i*2,0,16))
		assert(is_finite(h))
		terrain.data.get_normal(Vector3(16+i*2,0,16))
		await physics_frame
	var on:Dictionary=terrain.call("get_native_profiler_snapshot")
	assert(on.enabled and on.stages.height_query.calls>=12 and on.stages.clipmap_snap.calls>0)
	assert(on.stages.collision_update.calls>0)
	assert(on.stages.terrain_physics_tick.calls>0)
	for key:String in on.stages:
		var s:Dictionary=on.stages[key]
		assert(s.inclusive_ns>=s.self_ns and s.calls>=0)
		var count:int=0
		for v in s.histogram:count+=int(v)
		assert(count==s.calls)
	await p6_probe(terrain,camera)
	terrain.call("set_native_profiler_enabled",false)
	var before:Dictionary=terrain.call("get_native_profiler_snapshot")
	for i in range(10):terrain.data.get_height(Vector3(16,0,16))
	var after:Dictionary=terrain.call("get_native_profiler_snapshot")
	assert(after.stages.height_query.calls==before.stages.height_query.calls)
	var file:=FileAccess.open("user://native_profiler_smoke.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(on));file.close()
	# Stop native physics notifications while the camera is still valid.
	# Remove and destroy terrain synchronously on the main thread before
	# releasing its camera/clipmap/collision target.
	terrain.set_physics_process(false)
	root.remove_child(terrain)
	terrain.free()
	assert(not is_instance_valid(terrain))
	assert(is_instance_valid(camera) and camera.is_inside_tree())
	# Cross physics and process boundaries with the camera still alive.
	await physics_frame
	await process_frame
	camera.queue_free()
	await process_frame
	await physics_frame
	assert(not is_instance_valid(camera))
	print("FARE_NATIVE_PROFILER_SMOKE_PASS")
	quit()

func p6_probe(terrain:Terrain3D, camera:Camera3D) -> void:
	terrain.collision_mode=0
	terrain.material.world_background=0
	terrain.data.add_region_blank(Vector2i(1,0),true)
	var step:float=terrain.vertex_spacing
	var span:float=terrain.region_size*step
	# Asymmetric slopes and a hole; distinguish orientation from a flat test.
	for z in range(8):
		for x in range(8):
			terrain.data.set_height(Vector3(x*step,0,z*step),x*.125+z*.25)
	terrain.data.set_control_hole(Vector3(3*step,0,3*step),true)
	terrain.data.set_height(Vector3(span,0,4*step),2.0)
	var collision=terrain.get_collision()
	var dir:="user://fare_p6_fixture"
	var baked:Dictionary=collision.call("bake_full_collision_cache",dir)
	assert(baked.get("ok",false) and baked.count==2,"P6 bake")
	var points:Array[Vector2]=[]
	var rng:=RandomNumberGenerator.new();rng.seed=714612
	for i in range(10000):
		points.append(Vector2(rng.randf_range(-step,2*span+step),rng.randf_range(-step,span+step)))
	for i in range(32):
		points.append(Vector2((i%8+.3)*step,(i/8+.3)*step))
		points.append(Vector2(span+(i%3-1)*step*.25,(i+.2)*step))
	terrain.collision_mode=3
	await physics_frame
	await physics_frame
	var expected:=p6_rays(terrain,points)
	terrain.collision_mode=0
	terrain.set_meta("fare_p6_cache_dir",dir)
	var before:Dictionary=terrain.call("get_native_profiler_snapshot")
	terrain.collision_mode=3
	var after:Dictionary=terrain.call("get_native_profiler_snapshot")
	var stats:Dictionary=terrain.get_meta("fare_p6_cache_stats")
	assert(stats.hits==2 and stats.misses==0,"P6 cache hit")
	assert(after.stages.modified_height_query.calls==before.stages.modified_height_query.calls,"P6 must bypass sampling")
	await physics_frame
	await physics_frame
	var actual:=p6_rays(terrain,points)
	assert(expected.size()==actual.size())
	for i in range(expected.size()):
		assert(expected[i].is_empty()==actual[i].is_empty(),"P6 ray presence")
		if not expected[i].is_empty():
			assert(expected[i].position.distance_to(actual[i].position)<=.0001,"P6 ray position")
			assert(expected[i].normal.distance_to(actual[i].normal)<=.0001,"P6 ray normal")
	# Non-hole paint must not invalidate. A neighbor edge edit must invalidate
	# both shapes; fallback retains native physics.
	terrain.data.set_control_base_id(Vector3(2*step,0,2*step),2)
	collision.update(Vector2i.ZERO,false)
	stats=terrain.get_meta("fare_p6_cache_stats")
	assert(stats.hits==1 and stats.misses==0,"P6 paint only")
	terrain.data.set_height(Vector3(span,0,4*step),3.0)
	collision.update(Vector2i(1,0),false)
	stats=terrain.get_meta("fare_p6_cache_stats")
	assert(stats.misses==2 and stats.hits==0,"P6 edge invalidation")
	# Corrupt current source payload, require safe native fallback.
	baked=collision.call("bake_full_collision_cache",dir)
	assert(baked.get("ok",false))
	var f:=FileAccess.open(dir.path_join(baked.entries[0].file),FileAccess.WRITE)
	assert(f!=null)
	f.store_8(0);f.close()
	collision.update(Vector2i(2147483647,2147483647),false)
	stats=terrain.get_meta("fare_p6_cache_stats")
	assert(stats.misses==1 and stats.hits==1,"P6 corrupt fallback")
	var report:=FileAccess.open("user://p6_smoke.json",FileAccess.WRITE)
	assert(report!=null)
	report.store_string(JSON.stringify({"ray_count":points.size(),"bit_roundtrip":true,"paint_hit":true,"edge_misses":2,"corrupt_fallback":true,"cache_hit_modified_height_delta":0}))
	report.close()
	print("FARE_P6_SMOKE_PASS rays=",points.size())
func p6_rays(terrain:Terrain3D, points:Array[Vector2]) -> Array[Dictionary]:
	var out:Array[Dictionary]=[]
	var space:=terrain.get_world_3d().direct_space_state
	for p in points:
		var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,1000,p.y),Vector3(p.x,-1000,p.y))
		var hit:=space.intersect_ray(q)
		if hit.is_empty():out.append({})
		else:out.append({"position":hit.position,"normal":hit.normal})
	return out
