extends SceneTree
func _initialize():call_deferred("run")
func run():
	print("P5_API_STAGE create_terrain")
	var terrain:=Terrain3D.new()
	terrain.vertex_spacing=.5
	terrain.collision_mode=0
	terrain.free_editor_textures=false
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	camera.position=Vector3(4,8,4)
	print("P5_API_STAGE add_terrain")
	root.add_child(terrain)
	terrain.set_camera(camera)
	terrain.set_clipmap_target(camera)
	terrain.set_collision_target(camera)
	terrain.material.world_background=0
	print("P5_API_STAGE create_region")
	terrain.data.add_region_blank(Vector2i.ZERO,true)
	var n:int=terrain.region_size
	var step:float=terrain.vertex_spacing
	var rng:=RandomNumberGenerator.new()
	rng.seed=57120
	for z in range(18):
		for x in range(18):
			terrain.data.set_height(Vector3(x*step,0,z*step),rng.randf_range(-.12,.12))
	var c=terrain.get_collision()
	var dir:="user://p5_api"
	print("P5_API_STAGE bake")
	var baked:Dictionary=c.call("bake_full_collision_cache",dir)
	assert(baked.ok and baked.count==1)
	var raw:=FileAccess.get_file_as_bytes(dir.path_join(baked.entries[0].file))
	var heights:=raw.slice(64).to_float32_array()
	var blocked:=PackedByteArray()
	blocked.resize(n*n)
	blocked[3*n+3]=1
	terrain.set_meta("fare_p6_cache_dir",dir)
	print("P5_API_STAGE activate_collision")
	terrain.collision_mode=3
	await physics_frame
	await physics_frame
	assert(terrain.get_meta("fare_p6_cache_stats").hits==1)
	print("P5_API_STAGE physics_ready")
	var space:=terrain.get_world_3d().direct_space_state
	var points:=PackedVector3Array()
	for z in range(1,16):
		for x in range(1,16):
			if x==3 and z==3:continue
			for uv:Vector2 in [Vector2(.17,.36),Vector2(.71,.23),Vector2(.31,.81),Vector2(.82,.67)]:
				points.append(Vector3((x+uv.x)*step,0,(z+uv.y)*step))
	print("P5_API_STAGE batch")
	var batch:PackedFloat32Array=c.p5_test_batch(heights,blocked,n,step,Vector2.ZERO,points)
	assert(batch.size()==points.size()*4)
	var ray:=PhysicsRayQueryParameters3D.new()
	ray.collision_mask=1
	var max_h:float=0
	var max_n:float=0
	for i in range(points.size()):
		var p:=points[i]
		ray.from=p+Vector3.UP*.62
		ray.to=p-Vector3.UP*.75
		var hit:=space.intersect_ray(ray)
		assert(not hit.is_empty() and is_finite(batch[i*4]))
		var single:Vector4=c.p5_test_single(heights,blocked,n,step,Vector2.ZERO,p)
		assert(single==Vector4(batch[i*4],batch[i*4+1],batch[i*4+2],batch[i*4+3]))
		max_h=maxf(max_h,absf(hit.position.y-batch[i*4]))
		max_n=maxf(max_n,hit.normal.distance_to(Vector3(single.y,single.z,single.w)))
	assert(max_h<=.0002 and max_n<=.002)
	assert(is_nan(c.p5_test_single(heights,blocked,n,step,Vector2.ZERO,Vector3(3.17*step,0,3.36*step)).x))
	assert(is_nan(c.p5_test_single(heights,blocked,n,step,Vector2.ZERO,Vector3(2*step,0,2.36*step)).x))
	assert(is_nan(c.p5_test_single(heights,blocked,n,step,Vector2.ZERO,Vector3(2.17*step,10,2.36*step)).x))
	assert(c.p5_test_batch(heights,PackedByteArray(),n,step,Vector2.ZERO,points).is_empty())
	# Same 896 inputs, same output consumption, alternating order. 14-query
	# batches approximate a moving character tick rather than one giant batch.
	print("P5_API_STAGE benchmark")
	var chunks:Array[PackedVector3Array]=[]
	for i in range(0,points.size(),14):
		chunks.append(points.slice(i,mini(i+14,points.size())))
	var times:Dictionary={"ray":[],"single":[],"batch14":[]}
	var checksum:Dictionary={}
	for repeat in range(9):
		var order:Array[String]=["ray","single","batch14"] if repeat%2==0 else ["batch14","single","ray"]
		for mode in order:
			var sum:float=0
			var start:=Time.get_ticks_usec()
			for loop in range(8):
				if mode=="batch14":
					for group in chunks:
						var output:PackedFloat32Array=c.p5_test_batch(heights,blocked,n,step,Vector2.ZERO,group)
						for j in range(0,output.size(),4):sum+=output[j]+output[j+1]+output[j+2]+output[j+3]
				else:
					for p in points:
						if mode=="single":
							var hit:Vector4=c.p5_test_single(heights,blocked,n,step,Vector2.ZERO,p)
							sum+=hit.x+hit.y+hit.z+hit.w
						else:
							ray.from=p+Vector3.UP*.62
							ray.to=p-Vector3.UP*.75
							var hit:=space.intersect_ray(ray)
							var normal:Vector3=hit.normal
							sum+=hit.position.y+normal.x+normal.y+normal.z
			times[mode].append(float(Time.get_ticks_usec()-start)/(points.size()*8))
			checksum[mode]=sum
	var medians:Dictionary={}
	for mode in times:
		times[mode].sort()
		medians[mode]=times[mode][4]
	assert(absf(checksum.ray-checksum.single)<.2 and absf(checksum.ray-checksum.batch14)<.2)
	print("P5_API_REPORT ",JSON.stringify({"points":points.size(),"max_height_error":max_h,"max_normal_error":max_n,"median_us_per_query":medians,"samples":times,"checksums":checksum,"batch_size":14,"platform":OS.get_name()}))
	print("P5_API_PASS")
	print("P5_API_STAGE cleanup")
	terrain.set_physics_process(false)
	root.remove_child(terrain)
	terrain.free()
	await physics_frame
	camera.queue_free()
	await process_frame
	quit()
