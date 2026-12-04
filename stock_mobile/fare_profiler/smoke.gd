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
