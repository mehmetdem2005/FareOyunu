extends SceneTree
const CELL=preload("res://p5_cell.gd")
func _initialize():call_deferred("run")
func run():
	var terrain:=Terrain3D.new()
	terrain.vertex_spacing=.5
	terrain.collision_mode=0
	terrain.free_editor_textures=false
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	camera.position=Vector3(4,8,4)
	root.add_child(terrain)
	terrain.set_camera(camera)
	terrain.set_clipmap_target(camera)
	terrain.set_collision_target(camera)
	terrain.material.world_background=0
	terrain.data.add_region_blank(Vector2i.ZERO,true)
	var n:int=terrain.region_size
	var step:float=terrain.vertex_spacing
	var rng:=RandomNumberGenerator.new()
	rng.seed=57120
	for z in range(18):
		for x in range(18):
			# Nonplanar, asymmetric cells distinguish both triangulations.
			terrain.data.set_height(Vector3(x*step,0,z*step),rng.randf_range(-.4,.9))
	terrain.data.set_control_hole(Vector3(3*step,0,3*step),true)
	var dir:="user://p5_cell_fixture"
	var baked:Dictionary=terrain.get_collision().call("bake_full_collision_cache",dir)
	assert(baked.ok and baked.count==1)
	var raw:=FileAccess.get_file_as_bytes(dir.path_join(baked.entries[0].file))
	assert(raw.size()==64+(n+1)*(n+1)*4)
	var heights:=raw.slice(64).to_float32_array()
	terrain.set_meta("fare_p6_cache_dir",dir)
	terrain.collision_mode=3
	await physics_frame
	await physics_frame
	assert(terrain.get_meta("fare_p6_cache_stats").hits==1)
	var space:=terrain.get_world_3d().direct_space_state
	var err_h:Array[float]=[0.,0.,0.,0.]
	var err_n:Array[float]=[0.,0.,0.,0.]
	var mismatches:Array[int]=[0,0,0,0]
	var count:int=0
	var rejected:int=0
	for z in range(1,16):
		for x in range(1,16):
			for uv:Vector2 in [Vector2(.17,.36),Vector2(.71,.23),Vector2(.31,.81),Vector2(.82,.67)]:
				var a:=CELL.cell(heights,n,x,z,uv.x,uv.y,step,0)
				var b:=CELL.cell(heights,n,x,z,uv.x,uv.y,step,1)
				if a.is_empty() or b.is_empty():
					rejected+=1
					continue
				var p:=Vector3((x+uv.x)*step,4,(z+uv.y)*step)
				var q:=PhysicsRayQueryParameters3D.create(p,Vector3(p.x,-4,p.z),1)
				var hit:=space.intersect_ray(q)
				assert(not hit.is_empty(),"Unexpected missing finite cell")
				count+=1
				var alternatives:Array[Dictionary]=[a,b,a if (x+z)%2==0 else b,b if (x+z)%2==0 else a]
				for k in range(4):
					var dh:=absf(alternatives[k].height-hit.position.y)
					var dn:float=alternatives[k].normal.distance_to(hit.normal)
					err_h[k]=maxf(err_h[k],dh)
					err_n[k]=maxf(err_n[k],dn)
					if dh>.0002 or dn>.002:mismatches[k]+=1
	assert(count>800 and rejected>0)
	assert(CELL.cell(heights,n,1,1,0,.3,step,0).is_empty())
	assert(CELL.cell(heights,n,1,1,.4,.4,step,0).is_empty())
	var report:Dictionary={"physics_engine":ProjectSettings.get_setting("physics/3d/physics_engine"),"points":count,"rejected":rejected,"modes":["main","anti","checker_main","checker_anti"],"max_height_error":err_h,"max_normal_error":err_n,"mismatches":mismatches}
	print("P5_CELL_REPORT ",JSON.stringify(report))
	assert(mismatches.has(0),"No candidate diagonal matches exact physics")
	print("P5_CELL_CERTIFICATE_FIXTURE_PASS")
	terrain.set_physics_process(false)
	root.remove_child(terrain)
	terrain.free()
	await physics_frame
	camera.queue_free()
	await process_frame
	quit()
