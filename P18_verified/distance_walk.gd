extends "res://native_walk.gd"
var distance_button: Button
const MOBILE_FAR:=160.0
const MOBILE_LODS:=4

func _ready() -> void:
	super._ready()
	if not is_instance_valid(render_button):
		return
	camera.far=MOBILE_FAR
	terrain.mesh_lods=MOBILE_LODS
	distance_button=_button(render_button.get_parent(),"Görüş mesafesi A/B",run_distance)
	status.text="Mobil görüş: 160 m / 4 LOD · 25 cm yakın örnek"
	if OS.get_environment("STOCK_DISTANCE_CI")=="1":
		run_distance.call_deferred()

func _profile_changed(index: int) -> void:
	super._profile_changed(index)
	if not native_active and index==0 and is_instance_valid(camera):
		camera.far=MOBILE_FAR
		terrain.mesh_lods=MOBILE_LODS

func _case(id: String, far_m: float, lods: int, moving: bool=false) -> Dictionary:
	return {"id":id,"far_m":far_m,"lods":lods,"moving":moving}

func run_distance() -> void:
	if native_active or running or diagnostic.active:
		return
	native_active=true
	var test_ci:=OS.get_environment("STOCK_DISTANCE_CI")=="1"
	var controls: Array[Button]=[start_button,profile_choice,diagnostic_button,moving_button,native_button,render_button,distance_button,copy_button]
	var states: Array[bool]=[]
	for b in controls:
		states.append(b.disabled)
		b.disabled=true
	stick.reset()
	var saved_profile:=profile
	var saved_pose:=camera.global_transform
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var saved_mode: int=terrain.get_meta("stock_native_mode",0)
	var saved_collision: int=terrain.collision_mode
	var saved_far:=camera.far
	var saved_lods: int=terrain.mesh_lods
	var saved_mesh: int=terrain.mesh_size
	var vp:=get_viewport()
	var saved_scale:=vp.scaling_3d_scale
	var saved_cap:=Engine.max_fps
	var saved_vsync:=DisplayServer.window_get_vsync_mode()
	var rid:=vp.get_viewport_rid()
	var panel:=hud.get_parent().get_parent() as Control
	var saved_panel:=panel.visible
	var saved_stick: bool=stick.visible
	_profile_changed(0)
	var compare_mode:=2
	var variant:="distance_native48"
	terrain.set_meta("stock_native_mode",compare_mode)
	terrain.mesh_size=48
	terrain.collision_mode=1
	terrain.visible=true
	var cases: Array[Dictionary]=[
		_case("A_1200_lod7",1200.0,7),
		_case("B_160_lod7",160.0,7),
		_case("C_160_lod4",160.0,4),
		_case("D_1200_lod4",1200.0,4),
		_case("E_1200_lod7_repeat",1200.0,7),
		_case("F_move_1200_lod7",1200.0,7,true),
		_case("G_move_160_lod4",160.0,4,true),
		_case("H_move_1200_lod7_repeat",1200.0,7,true)
	]
	var rows: Array[Dictionary]=[]
	var failed: String=""
	var reference: Image
	var repeat_checks: Array[Dictionary]=[]
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for c in cases:
		panel.show()
		stick.show()
		status.text="Görüş A/B: "+str(c.id)
		Engine.max_fps=60
		vp.scaling_3d_scale=1.0
		camera.far=float(c.far_m)
		terrain.mesh_lods=int(c.lods)
		var profile_result: Dictionary=MobileProfile.apply(terrain,"v2")
		if not profile_result.get("ok",false):
			failed="profile failed"
			break
		_pose(280,55,PI)
		panel.hide()
		stick.hide()
		await _settle()
		if not c.moving:
			var im:=await _image()
			if test_ci:
				DirAccess.make_dir_recursive_absolute("res://distance_evidence")
				im.save_png("res://distance_evidence/"+str(c.id)+".png")
			if c.id=="A_1200_lod7":
				reference=im
			elif c.id=="E_1200_lod7_repeat":
				var check:=_diff(reference,im)
				repeat_checks.append(check)
				print("STOCK_DISTANCE_REPEAT ",JSON.stringify(check))
				if not check.get("ok",false):
					failed="reference changed"
		var warm:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-warm<1500000:
			await get_tree().process_frame
		var fr: Array[float]=[]
		var gp: Array[float]=[]
		var cp: Array[float]=[]
		var ph: Array[float]=[]
		var process: Array[float]=[]
		var draws: Array[float]=[]
		var prim: Array[float]=[]
		var begin:=Time.get_ticks_usec()
		var last:=begin
		var duration_s:=4.0 if test_ci else 10.0
		while true:
			await get_tree().process_frame
			var now:=Time.get_ticks_usec()
			var elapsed:=float(now-begin)/1000000.0
			fr.append(float(now-last)/1000.0)
			last=now
			var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var cpu:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(gpu) and gpu>0.0:
				gp.append(gpu)
			if is_finite(cpu) and cpu>0.0:
				cp.append(cpu)
			ph.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
			process.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			prim.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			if elapsed>=duration_s and fr.size()>=12:
				break
			if c.moving:
				_pose(280+8*sin(elapsed*.35),55+elapsed*6,PI+.18*sin(elapsed*.45))
		var mean: float=diagnostic._avg(fr)
		var row: Dictionary=c.duplicate()
		row.merge({"fps":1000.0/mean,"mean_ms":mean,"p95_ms":diagnostic._p95(fr),"max_ms":fr.max(),"gpu_ms":diagnostic._avg(gp),"gpu_n":gp.size(),"render_cpu_ms":diagnostic._avg(cp),"cpu_n":cp.size(),"process_ms":diagnostic._avg(process),"physics_ms":diagnostic._avg(ph),"draws":diagnostic._avg(draws),"primitives":diagnostic._avg(prim),"actual_cap":Engine.max_fps,"reported_vsync":DisplayServer.window_get_vsync_mode(),"viewport":[vp.size.x,vp.size.y],"actual_scale":vp.scaling_3d_scale,"variant":variant,"static_memory":Performance.get_monitor(Performance.MEMORY_STATIC),"video_memory":Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED),"texture_memory":Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED),"frame_ms":fr})
		row["actual_far"]=camera.far
		row["actual_lods"]=terrain.mesh_lods
		row["vertex_spacing"]=terrain.vertex_spacing
		if float(row.primitives)<10000.0:
			failed="visible terrain missing"
		rows.append(row)
		row["native_stats"]=terrain.get_meta("stock_native_stats",{})
		print("STOCK_DISTANCE_CASE ",JSON.stringify(row))
		if not failed.is_empty():
			break
	Engine.max_fps=saved_cap
	DisplayServer.window_set_vsync_mode(saved_vsync)
	vp.scaling_3d_scale=saved_scale
	_profile_changed(saved_profile)
	terrain.set_meta("stock_native_mode",saved_mode)
	terrain.collision_mode=saved_collision
	terrain.mesh_size=saved_mesh
	terrain.mesh_lods=saved_lods
	camera.far=saved_far
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	panel.visible=saved_panel
	stick.visible=saved_stick
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var complete: bool=rows.size()==cases.size() and repeat_checks.size()==1 and failed.is_empty()
	var result: Dictionary={"schema":"stock-distance-v1","complete":complete,"failure":failed,"cases":rows,"repeat_checks":repeat_checks,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_video_adapter_api_version(),"godot":Engine.get_version_info(),"os":OS.get_name(),"os_version":OS.get_version(),"ci_software":test_ci,"world":fixture,"gpu_timestamps_optional":true,"thermal_counters_available":false,"native_mode_requested":compare_mode,"variant":variant,"native_stats":terrain.get_meta("stock_native_stats",{})}
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_distance.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	for i in range(controls.size()):
		controls[i].disabled=states[i]
	copy_button.disabled=file==null
	native_active=false
	status.text="Görüş A/B: %d/%d · JSON kopyala"%[rows.size(),cases.size()]
	print("STOCK_DISTANCE_DONE cases=",rows.size()," complete=",complete," saved=",file!=null)
	if test_ci:
		get_tree().quit(0 if complete and file!=null else 1)
