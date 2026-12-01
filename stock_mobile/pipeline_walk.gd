extends "res://native_walk.gd"
const PipelineFlat=preload("res://pipeline_flat.gdshader")
const PipelineUnlit=preload("res://pipeline_unlit.gdshader")
var pipeline_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(render_button):
		return
	pipeline_button=_button(render_button.get_parent(),"Kök neden / donanım A/B",run_pipeline)
	if OS.get_environment("STOCK_PIPELINE_CI")=="1":
		run_pipeline.call_deferred()

func _case(id: String, scale: float, shader: String, visible: bool, collision: int, capped: bool, moving: bool=false) -> Dictionary:
	return {"id":id,"scale":scale,"shader":shader,"visible":visible,"collision":collision,"capped":capped,"moving":moving}

func run_pipeline() -> void:
	if native_active or running or diagnostic.active:
		return
	native_active=true
	var test_ci:=OS.get_environment("STOCK_PIPELINE_CI")=="1"
	var controls: Array[Button]=[start_button,profile_choice,diagnostic_button,moving_button,native_button,render_button,pipeline_button,copy_button]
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
	var vp:=get_viewport()
	var saved_scale:=vp.scaling_3d_scale
	var saved_cap:=Engine.max_fps
	var saved_vsync:=DisplayServer.window_get_vsync_mode()
	var rid:=vp.get_viewport_rid()
	var panel:=hud.get_parent().get_parent() as Control
	var saved_panel:=panel.visible
	var saved_stick: bool=stick.visible
	_profile_changed(0)
	# Mode zero is upstream clipmap behavior in the patched library.
	var mode_text:=OS.get_environment("STOCK_REGRESSION_NATIVE_MODE")
	var variant:=OS.get_environment("STOCK_REGRESSION_VARIANT")
	if variant.is_empty() and FileAccess.file_exists("res://regression_variant.txt"):
		variant=FileAccess.get_file_as_string("res://regression_variant.txt").strip_edges()
	var compare_mode: int=(2 if variant.is_empty() else 0) if mode_text.is_empty() else int(mode_text)
	terrain.set_meta("stock_native_mode",compare_mode)
	terrain.mesh_size=48
	terrain.mesh_lods=7
	var cases: Array[Dictionary]=[
		_case("A_original_cap60",1.0,"v2",true,1,true),
		_case("B_uncapped",1.0,"v2",true,1,false),
		_case("C_pixels75",.75,"v2",true,1,false),
		_case("D_pixels50",.5,"v2",true,1,false),
		_case("E_flat_lit",1.0,"flat",true,1,false),
		_case("F_unlit",1.0,"unlit",true,1,false),
		_case("G_hidden",1.0,"v2",false,1,false),
		_case("H_move_physics",1.0,"v2",true,1,false,true),
		_case("I_move_no_physics",1.0,"v2",true,0,false,true),
		_case("J_uncapped_repeat",1.0,"v2",true,1,false),
		_case("K_original_repeat",1.0,"v2",true,1,true)
	]
	var rows: Array[Dictionary]=[]
	var failed: String=""
	var reference: Image
	var repeat_checks: Array[Dictionary]=[]
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for c in cases:
		panel.show()
		stick.show()
		status.text="Kök neden A/B: "+str(c.id)
		Engine.max_fps=60 if c.capped else 0
		DisplayServer.window_set_vsync_mode(saved_vsync if c.capped else DisplayServer.VSYNC_DISABLED)
		vp.scaling_3d_scale=float(c.scale)
		terrain.collision_mode=int(c.collision)
		terrain.visible=bool(c.visible)
		match c.shader:
			"flat":
				_render_shader(PipelineFlat)
			"unlit":
				_render_shader(PipelineUnlit)
			_:
				var profile_result: Dictionary=MobileProfile.apply(terrain,"v2")
				if not profile_result.get("ok",false):
					failed="profile failed"
					break
		_pose(280,55,PI)
		panel.hide()
		stick.hide()
		await _settle()
		if c.id in ["A_original_cap60","K_original_repeat"]:
			var im:=await _image()
			if c.id=="A_original_cap60":
				reference=im
				if test_ci and OS.get_environment("STOCK_REGRESSION_VARIANT")!="":
					im.save_png("res://regression_reference.png")
			else:
				var check:=_diff(reference,im)
				repeat_checks.append(check)
				print("STOCK_PIPELINE_REPEAT ",JSON.stringify(check))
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
		if c.visible and float(row.primitives)<10000.0:
			failed="visible terrain missing"
		rows.append(row)
		row["native_stats"]=terrain.get_meta("stock_native_stats",{})
		print("STOCK_PIPELINE_CASE ",JSON.stringify(row))
		if not failed.is_empty():
			break
	Engine.max_fps=saved_cap
	DisplayServer.window_set_vsync_mode(saved_vsync)
	vp.scaling_3d_scale=saved_scale
	_profile_changed(saved_profile)
	terrain.set_meta("stock_native_mode",saved_mode)
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	panel.visible=saved_panel
	stick.visible=saved_stick
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var complete: bool=rows.size()==cases.size() and repeat_checks.size()==1 and failed.is_empty()
	var result: Dictionary={"schema":"stock-pipeline-v1","complete":complete,"failure":failed,"cases":rows,"repeat_checks":repeat_checks,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_video_adapter_api_version(),"godot":Engine.get_version_info(),"os":OS.get_name(),"os_version":OS.get_version(),"ci_software":test_ci,"world":fixture,"gpu_timestamps_optional":true,"thermal_counters_available":false,"native_mode_requested":compare_mode,"variant":variant,"native_stats":terrain.get_meta("stock_native_stats",{})}
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_pipeline.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	for i in range(controls.size()):
		controls[i].disabled=states[i]
	copy_button.disabled=file==null
	native_active=false
	status.text="Kök neden A/B: %d/%d · JSON kopyala"%[rows.size(),cases.size()]
	print("STOCK_PIPELINE_DONE cases=",rows.size()," complete=",complete," saved=",file!=null)
	if test_ci:
		get_tree().quit(0 if complete and file!=null else 1)
