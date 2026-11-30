extends RefCounted
const Guard=preload("res://walk_shader_bounds.gd")
const Light=preload("res://stock_lightweight_benchmark.gdshader")
const MobileProfile=preload("res://addons/terrain_3d/src/mobile_shader_profile.gd")
var host: Node3D
var results: Array[Dictionary]=[]
var active:=false
var ci:=false
var pose:=Transform3D.IDENTITY
var rid:=RID()
func _init(owner: Node3D) -> void:
	host=owner
func _avg(a: Array[float]) -> Variant:
	if a.is_empty():
		return null
	var total:=0.0
	for n in a:
		total+=n
	return total/a.size()
func _p95(a: Array[float]) -> Variant:
	if a.is_empty():
		return null
	var b:=a.duplicate()
	b.sort()
	return b[clampi(ceili(b.size()*.95)-1,0,b.size()-1)]
func run() -> void:
	if active or host.running:
		return
	active=true
	ci=OS.get_environment("STOCK_WALK_DIAG_CI")=="1"
	var t: Terrain3D=host.terrain
	var vp: Viewport=host.get_viewport()
	rid=vp.get_viewport_rid()
	var saved_scale: float=vp.scaling_3d_scale
	var saved_profile: int=host.profile
	var saved_pose: Transform3D=host.camera.global_transform
	var saved_yaw: float=host.yaw
	var saved_pitch: float=host.pitch
	host.stick.reset()
	host.start_button.disabled=true
	host.profile_choice.disabled=true
	host.diagnostic_button.disabled=true
	host.moving_button.disabled=true
	host.copy_button.disabled=true
	host._spawn()
	pose=host.camera.global_transform
	RenderingServer.viewport_set_measure_render_time(rid,true)
	results.clear()
	var cases: Array[Dictionary]=[
		{"id":"A_full_fast","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"B_full_original_guard","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"original"},
		{"id":"C_lightweight","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"light"},
		{"id":"M_mobile_v1","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"mobile_v1"},
		{"id":"N_mobile_v2","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"mobile"},
		{"id":"O_single_v2","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"single"},
		{"id":"P_mobile32","mesh":32,"lod":8,"scale":1.0,"visible":true,"collision":1,"shader":"mobile"},
		{"id":"Q_mobile16","mesh":16,"lod":9,"scale":1.0,"visible":true,"collision":1,"shader":"mobile"},
		{"id":"N_mobile_repeat","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"mobile"},
		{"id":"A_repeat","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"D_mesh32_lod8","mesh":32,"lod":8,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"E_mesh16_lod9","mesh":16,"lod":9,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"F_scale75","mesh":48,"lod":7,"scale":.75,"visible":true,"collision":1,"shader":"fast"},
		{"id":"G_no_terrain","mesh":48,"lod":7,"scale":1.0,"visible":false,"collision":1,"shader":"fast"},
		{"id":"H_no_collision","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":0,"shader":"fast"},
		{"id":"A_final","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"fast"}
	]
	var failure: String=""
	var reference_image: Image
	var visual_checks: Array[Dictionary]=[]
	for c in cases:
		t.visible=true
		t.mesh_size=int(c.mesh)
		t.mesh_lods=int(c.lod)
		t.collision_mode=int(c.collision)
		vp.scaling_3d_scale=float(c.scale)
		if c.shader in ["mobile","mobile_v1","single"]:
			var m: Dictionary=MobileProfile.apply(t,"v1" if c.shader=="mobile_v1" else ("single" if c.shader=="single" else "v2"))
			if not m.get("ok",false):
				failure="mobile profile "+str(m)
				break
		elif c.shader=="light":
			if t.data.get_region_count()!=16 or t.region_size!=512 or t.assets.get_texture_count()!=1:
				failure="lightweight fixture mismatch"
				break
			t.material.shader_override_enabled=false
			t.material.shader_override=Light.duplicate()
			t.material.shader_override_enabled=true
			t.material.set_shader_param("auto_base_texture",0)
			t.material.set_shader_param("auto_overlay_texture",0)
			t.material.set_shader_param("macro_variation_enabled",false)
		else:
			var g: Dictionary=Guard.apply(t.material,t.data.get_region_count(),c.shader=="fast")
			if not g.get("ok",false):
				failure="guard failure "+str(g)
				break
		t.visible=bool(c.visible)
		host.camera.global_transform=pose
		host.status.text="Teşhis: "+str(c.id)+" / "+str(cases.size())
		var warm:=Time.get_ticks_usec()
		var n:=0
		while Time.get_ticks_usec()-warm<(1000000 if ci else 2500000) or n<8:
			await host.get_tree().process_frame
			n+=1
		if ci and c.id in ["M_mobile_v1","N_mobile_v2","O_single_v2","N_mobile_repeat"]:
			await RenderingServer.frame_post_draw
			var im: Image=vp.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			# Exclude the HUD/joystick band; same fixed camera and actual rendered pixels.
			var crop: Image=im.get_region(Rect2i(Vector2i(im.get_width()/2,im.get_height()/3),Vector2i(im.get_width()/2,im.get_height()*2/3)))
			if c.id=="M_mobile_v1":
				reference_image=crop
			elif reference_image!=null and reference_image.get_size()==crop.get_size():
				var aa:=reference_image.get_data()
				var bb:=crop.get_data()
				var total:=0
				var peak:=0
				var above:=0
				for k in range(aa.size()):
					var d:=absi(int(aa[k])-int(bb[k]))
					total+=d
					peak=maxi(peak,d)
					above+=int(d>3)
				var vis: Dictionary={"case":c.id,"mean_rgb_byte_delta":float(total)/maxi(aa.size(),1),"max_rgb_byte_delta":peak,"channels_above_3":above,"channels":aa.size()}
				visual_checks.append(vis)
				print("STOCK_V2_VISUAL ",JSON.stringify(vis))
		var frame: Array[float]=[]
		var cpu: Array[float]=[]
		var gpu: Array[float]=[]
		var draws: Array[float]=[]
		var prims: Array[float]=[]
		var physics: Array[float]=[]
		var process: Array[float]=[]
		var start:=Time.get_ticks_usec()
		var last:=start
		while Time.get_ticks_usec()-start<(1500000 if ci else 5000000) or frame.size()<8:
			await host.get_tree().process_frame
			var now:=Time.get_ticks_usec()
			frame.append(float(now-last)/1000.0)
			last=now
			var gtime:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var ctime:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(gtime) and gtime>0.0:
				gpu.append(gtime)
			if is_finite(ctime) and ctime>0.0:
				cpu.append(ctime)
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
			process.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		var mean: float=float(_avg(frame))
		var row: Dictionary=c.duplicate()
		row.merge({"fps":1000.0/mean,"frame_mean_ms":mean,"frame_p95_ms":_p95(frame),"frame_count":frame.size(),"render_cpu_ms":_avg(cpu),"gpu_ms":_avg(gpu),"gpu_n":gpu.size(),"cpu_n":cpu.size(),"draws_mean":_avg(draws),"primitives_mean":_avg(prims),"physics_ms":_avg(physics),"process_ms":_avg(process),"frame_ms":frame})
		results.append(row)
		print("STOCK_DIAG_CASE ",JSON.stringify(row))
	# Restore exact profile and camera; diagnostic changes are not shipping settings.
	vp.scaling_3d_scale=saved_scale
	host._profile_changed(saved_profile)
	host.camera.global_transform=saved_pose
	host.yaw=saved_yaw
	host.pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var payload: Dictionary={"schema":"stock-fixed-ab-v1","cases":results,"visual_checks":visual_checks,"complete":results.size()==cases.size() and failure.is_empty(),"failure":failure,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"godot":Engine.get_version_info(),"viewport":[vp.size.x,vp.size.y],"camera_position":[pose.origin.x,pose.origin.y,pose.origin.z],"world":host.fixture,"ci_software":ci}
	host.report_text=JSON.stringify(payload)
	var path: String="user://Terrain3D_AB_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_string(host.report_text)
		file.close()
	host.status.text="Teşhis tamam: "+str(results.size())+"/"+str(cases.size())+" · JSON kopyala"
	host.start_button.disabled=false
	host.profile_choice.disabled=false
	host.diagnostic_button.disabled=false
	host.moving_button.disabled=false
	host.copy_button.disabled=false
	active=false
	print("STOCK_DIAG_DONE cases=",results.size()," saved=",file!=null," complete=",payload.complete)
	if ci:
		host.get_tree().quit(0 if file!=null and payload.complete else 1)

# Independent moving A/B. Same source terrain, shader, mesh, path, render scale.
# The disabled collision case is diagnostic ONLY; the walking scene always restores physics.
func run_moving() -> void:
	if active or host.running:
		return
	active=true
	var test_ci: bool=OS.get_environment("STOCK_WALK_MOVE_CI")=="1"
	var t: Terrain3D=host.terrain
	var vp: Viewport=host.get_viewport()
	var saved_profile: int=host.profile
	var saved_pose: Transform3D=host.camera.global_transform
	var saved_yaw: float=host.yaw
	var saved_pitch: float=host.pitch
	var saved_shape: int=t.collision_shape_size
	var saved_radius: int=t.collision_radius
	var saved_mode: int=t.collision_mode
	var saved_scale: float=vp.scaling_3d_scale
	host.stick.reset()
	host.start_button.disabled=true
	host.profile_choice.disabled=true
	host.diagnostic_button.disabled=true
	host.moving_button.disabled=true
	host.copy_button.disabled=true
	host._spawn()
	rid=vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var cases: Array[Dictionary]=[
		{"id":"dynamic16","mode":1,"shape":16},
		{"id":"dynamic32","mode":1,"shape":32},
		{"id":"full_prebuilt","mode":3,"shape":16},
		{"id":"no_collision","mode":0,"shape":16},
		{"id":"dynamic16_repeat","mode":1,"shape":16}
	]
	var data: Array[Dictionary]=[]
	var failed: String=""
	var route_s: float=8.0 if test_ci else 24.0
	t.visible=true
	t.mesh_size=48
	t.mesh_lods=7
	vp.scaling_3d_scale=1.0
	var material: Dictionary=MobileProfile.apply(t,"v2")
	if not material.get("ok",false):
		failed="mobile shader setup"
	for c in cases:
		if not failed.is_empty():
			break
		host.status.text="Hareket testi: "+str(c.id)
		# Reset pose before constructing collision and wait for physics sync.
		host._spawn()
		var build_start:=Time.get_ticks_usec()
		t.collision_mode=0
		var static_before: float=Performance.get_monitor(Performance.MEMORY_STATIC)
		t.collision_radius=64
		t.collision_shape_size=int(c.shape)
		t.collision_mode=int(c.mode)
		var build_ms:=float(Time.get_ticks_usec()-build_start)/1000.0
		var static_after: float=Performance.get_monitor(Performance.MEMORY_STATIC)
		var warm:=Time.get_ticks_usec()
		var n:=0
		while Time.get_ticks_usec()-warm<1500000 or n<12:
			await host.get_tree().process_frame
			n+=1
		var ray_check: Dictionary={}
		if c.id=="full_prebuilt":
			await host.get_tree().physics_frame
			ray_check=_verify_full_collision(t)
			print("STOCK_FULL_RAY ",JSON.stringify(ray_check))
			if not ray_check.ok:
				failed="full collision ray validation"
				break
		var frames: Array[float]=[]
		var gpu: Array[float]=[]
		var cpu: Array[float]=[]
		var physics: Array[float]=[]
		var spikes: Array[Dictionary]=[]
		var misses:=0
		var crossed:=0
		var prior_cell:=Vector2i.ZERO
		var prev_pos: Vector3=host.camera.position
		var start:=Time.get_ticks_usec()
		var last:=start
		while true:
			await host.get_tree().process_frame
			var now:=Time.get_ticks_usec()
			var elapsed:=float(now-start)/1000000.0
			var frame_ms:=float(now-last)/1000.0
			last=now
			var p: Vector3=host.camera.position
			var step: float=t.vertex_spacing*t.collision_shape_size
			var cell:=Vector2i(floori(p.x/step+.5),floori(p.z/step+.5))
			if not frames.is_empty() and cell!=prior_cell:
				crossed+=1
			var ph:=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
			var gt:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var ct:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			frames.append(frame_ms)
			physics.append(ph)
			if is_finite(gt) and gt>0.0:
				gpu.append(gt)
			if is_finite(ct) and ct>0.0:
				cpu.append(ct)
			if frame_ms>50.0:
				spikes.append({"t_s":elapsed,"frame_ms":frame_ms,"physics_ms":ph,"gpu_ms":gt,"cpu_ms":ct,"position":[p.x,p.y,p.z],"previous_position":[prev_pos.x,prev_pos.y,prev_pos.z],"cell":[cell.x,cell.y],"previous_cell":[prior_cell.x,prior_cell.y]})
			prior_cell=cell
			prev_pos=p
			if elapsed>=route_s:
				break
			# Same analytic route at 6 m/s along Z, with small smooth lateral variation.
			var target:=Vector3(280.0+8.0*sin(elapsed*.35),0.0,55.0+elapsed*6.0)
			var h: float=t.data.get_height(target)
			if not is_finite(h):
				misses+=1
				continue
			target.y=h+1.7
			host.camera.position=target
			host.camera.rotation=Vector3(-.06,PI+.18*sin(elapsed*.45),0.0)
		var mean: float=float(_avg(frames))
		var row: Dictionary=c.duplicate()
		row.merge({"fps":1000.0/mean,"frame_mean_ms":mean,"p95_ms":_p95(frames),"max_ms":frames.max(),"frames":frames.size(),"physics_mean_ms":_avg(physics),"physics_p95_ms":_p95(physics),"physics_max_ms":physics.max(),"gpu_mean_ms":_avg(gpu),"gpu_n":gpu.size(),"cpu_mean_ms":_avg(cpu),"cpu_n":cpu.size(),"build_ms":build_ms,"static_allocator_delta_bytes":static_after-static_before,"full_collision_rays":ray_check,"grid_crossings":crossed,"ground_query_misses":misses,"spikes":spikes,"frame_ms":frames})
		data.append(row)
		print("STOCK_MOVE_CASE ",JSON.stringify(row))
		if misses!=0 or crossed<1:
			failed="route verification"
			break
	# Restore original physics parameters and chosen profile.
	t.collision_mode=0
	t.collision_radius=saved_radius
	t.collision_shape_size=saved_shape
	t.collision_mode=saved_mode
	vp.scaling_3d_scale=saved_scale
	host._profile_changed(saved_profile)
	host.camera.global_transform=saved_pose
	host.yaw=saved_yaw
	host.pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var payload: Dictionary={"schema":"stock-moving-ab-v1","cases":data,"complete":data.size()==cases.size() and failed.is_empty(),"failure":failed,"route_s":route_s,"collision_radius_samples":64,"spacing_m":t.vertex_spacing,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"godot":Engine.get_version_info(),"viewport":[vp.size.x,vp.size.y],"world":host.fixture,"shader":material,"ci_software":test_ci}
	host.report_text=JSON.stringify(payload)
	var path: String="user://Terrain3D_Move_AB_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_string(host.report_text)
		file.close()
	host.status.text="Hareket testi: "+str(data.size())+"/5 · JSON kopyala"
	host.start_button.disabled=false
	host.profile_choice.disabled=false
	host.diagnostic_button.disabled=false
	host.moving_button.disabled=false
	host.copy_button.disabled=false
	active=false
	print("STOCK_MOVE_DONE cases=",data.size()," saved=",file!=null," complete=",payload.complete)
	if test_ci:
		host.get_tree().quit(0 if file!=null and payload.complete else 1)

# Exact grid vertices (0.25 m spacing); no camera-height query can substitute
# for a genuine PhysicsServer ray. Test all 16 regions and both sides of seams.
func _verify_full_collision(t: Terrain3D) -> Dictionary:
	var coords: Array[Vector2]=[]
	for rz in range(4):
		for rx in range(4):
			coords.append(Vector2(rx*128.0+64.0,rz*128.0+64.0))
	for seam in [128.0,256.0,384.0]:
		for offset in [-.25,0.0,.25]:
			for across in [64.0,192.0,320.0,448.0]:
				coords.append(Vector2(seam+offset,across))
				coords.append(Vector2(across,seam+offset))
	var state: PhysicsDirectSpaceState3D=host.get_world_3d().direct_space_state
	var misses:=0
	var mismatches:=0
	var max_error:=0.0
	var failures: Array[Dictionary]=[]
	for pos in coords:
		var expected: float=t.data.get_height(Vector3(pos.x,0,pos.y))
		var query:=PhysicsRayQueryParameters3D.create(Vector3(pos.x,200.0,pos.y),Vector3(pos.x,-100.0,pos.y),t.collision_layer)
		var hit: Dictionary=state.intersect_ray(query)
		if hit.is_empty() or not is_finite(expected):
			misses+=1
			failures.append({"xz":[pos.x,pos.y],"reason":"missing ray or height"})
			continue
		var actual: Vector3=hit.position
		var error:=absf(actual.y-expected)
		max_error=maxf(max_error,error)
		if error>.05:
			mismatches+=1
			failures.append({"xz":[pos.x,pos.y],"expected":expected,"actual":actual.y,"error":error})
	return {"ok":misses==0 and mismatches==0,"rays":coords.size(),"misses":misses,"mismatches":mismatches,"max_height_error_m":max_error,"tolerance_m":.05,"failures":failures}
