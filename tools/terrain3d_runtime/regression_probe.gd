extends RefCounted
# Explicit stationary diagnostic, only used in experiment package.
# No automatic quality changes; no native geometry, height, control or collision edits.
const OLD_SHADER=preload("res://shaders/world_surface_reference.gdshader")
const NEW_SHADER=preload("res://shaders/world_surface.gdshader")
const SPECIALIZED=preload("res://shaders/world_surface_procedural.gdshader")
const SETTINGS=["ground_level","region_blend","flat_terrain_normals","textures_enabled","blend_sharpness","auto_slope","auto_height_reduction","auto_base_texture","auto_overlay_texture","far_exact_texture_skip","far_texture_skip_start_m","soil_tex","rock_tex","sand_tex","grass_tex"]
const PBR=["tf_pbr_preview_slot","tf_active_material_count","tf_control_paint_enabled","tf_pbr_debug_channel","tf_pbr_relief","tf_triplanar_enabled","tf_exact_pbr_skip","tf_relief_far_start","tf_relief_footprint_fade"]
var running:=false
var canceled:=false

static func stats(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {"n":0,"mean_ms":null,"p50_ms":null,"p95_ms":null,"p99_ms":null}
	var sorted:=values.duplicate()
	sorted.sort()
	var total:=0.0
	for value in values:
		total+=value
	var n:=values.size()
	return {"n":n,"mean_ms":total/n,"p50_ms":sorted[ceili(n*.5)-1],"p95_ms":sorted[ceili(n*.95)-1],"p99_ms":sorted[ceili(n*.99)-1],"max_ms":sorted[-1]}

func _switch(material: Object, shader: Shader, saved: Dictionary) -> bool:
	material.set("shader_override",shader)
	material.set("shader_override_enabled",true)
	for key in SETTINGS:
		if saved[key] != null:
			material.call("set_shader_param",key,saved[key])
	if shader==NEW_SHADER:
		for key in PBR:
			if saved.has(key) and saved[key] != null:
				material.call("set_shader_param",key,saved[key])
	# Validate identity and all four procedural samplers after native rebind.
	if material.get("shader_override")!=shader:
		return false
	for key in ["soil_tex","rock_tex","sand_tex","grass_tex"]:
		if material.call("get_shader_param",key)!=saved[key]:
			return false
	return true

func run(game: Node3D, short_ci: bool=false) -> Dictionary:
	if running or game.backend==null or game.loading or not game.ready_to_walk:
		return {"ok":false,"reason":"world not ready"}
	if RenderingServer.get_current_rendering_method()!="mobile":
		return {"ok":false,"reason":"Mobile renderer required"}
	var terrain: Node3D=game.backend.terrain
	var material: Object=terrain.get("material")
	var assets: Object=terrain.get("assets")
	var data: Object=terrain.get("data")
	if material==null or assets==null or data==null or int(assets.call("get_texture_count"))!=0 or material.get("shader_override")!=SPECIALIZED:
		return {"ok":false,"reason":"only unchanged procedural fixture accepted"}
	if game.preview_range.mode!=0 or not is_equal_approx(game.get_viewport().scaling_3d_scale,1.0) or game.far_material_skip:
		return {"ok":false,"reason":"select reference range, 100% resolution, far skip off"}
	var params: Dictionary={}
	for key in SETTINGS:
		params[key]=material.call("get_shader_param",key)
	# Full shader defaults for the explicitly unpainted fixture.
	params.merge({"tf_pbr_preview_slot":-1,"tf_active_material_count":0,"tf_control_paint_enabled":false,"tf_pbr_debug_channel":0,"tf_triplanar_enabled":false})
	for key in ["soil_tex","rock_tex","sand_tex","grass_tex"]:
		if not params[key] is Texture2D:
			return {"ok":false,"reason":"missing sampler "+key}
	running=true
	canceled=false
	var vp: Viewport=game.get_viewport()
	var rid:=vp.get_viewport_rid()
	var original_size:=vp.get_visible_rect().size
	var original_scale:=vp.scaling_3d_scale
	var original_pose: Transform3D=game.camera.global_transform
	var original_player: Vector3=game.player.global_position
	var original_far: float=game.camera.far
	var original_visibility: bool=terrain.visible
	var region_count:=int(data.call("get_region_count"))
	var original_physics: bool=game.is_physics_processing()
	var original_input: bool=game.is_processing_input()
	var original_process: bool=game.is_processing()
	var original_fps:=Engine.max_fps
	var original_vsync:=DisplayServer.window_get_vsync_mode()
	var original_recording: bool=game.recorder.active
	game.reset_touch()
	game.menu.hide()
	game.set_physics_process(false)
	game.set_process_input(false)
	game.set_process(false)
	game.recorder.active=false
	game.player.velocity=Vector3.ZERO
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var report: Dictionary={"schema":1,"build":"TF_RECOVERY_FIXED_PROCEDURAL_V1","engine":Engine.get_version_info(),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"gpu_api":RenderingServer.get_video_adapter_api_version(),"os":OS.get_name(),"device":OS.get_model_name(),"frame_pacing_setting":ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing"),"swappy_mode_setting":ProjectSettings.get_setting("display/window/frame_pacing/android/swappy_mode"),"vsync_actual":original_vsync,"fps_cap":original_fps,"refresh_hz":DisplayServer.screen_get_refresh_rate(),"viewport":[original_size.x,original_size.y],"camera":str(original_pose),"player":str(original_player),"camera_far":original_far,"regions":region_count,"spacing":terrain.get("vertex_spacing"),"lods":terrain.get("mesh_lods"),"mesh_size":terrain.get("mesh_size"),"world_manifest_sha256":FileAccess.get_sha256("res://world/world.json"),"old_shader_sha256":FileAccess.get_sha256("res://shaders/world_surface_reference.gdshader"),"new_shader_sha256":FileAccess.get_sha256("res://shaders/world_surface.gdshader"),"cases":[],"ok":false,"ci_functional_only":short_ci}
	var err: String=""
	var ui_layer: CanvasLayer = game.status.get_parent().get_parent() as CanvasLayer
	# Find the actual CanvasLayer without assuming nested Control structure.
	var node: Node = game.status
	while node != null and not node is CanvasLayer:
		node = node.get_parent()
	ui_layer = node as CanvasLayer
	var shots: Dictionary={}
	var shot_dir:=OS.get_environment("TF_RECOVERY_PIXEL_DIR")
	if short_ci and not shot_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(shot_dir)
	var focus_false_frames := 0
	if short_ci and ui_layer != null:
		ui_layer.hide()
	# A/B/A distinguishes shader cost from time drift; low-resolution and hidden
	# controls are diagnostic only, restored before normal play resumes.
	for case: String in ["A_specialized","B_full_shader","A_repeat","B_old_shader","A_full_again","C_75pct","A_native_again","D_no_terrain","A_final"]:
		if canceled:
			err="canceled"
			break
		var use_old:=case=="B_old_shader"
		var selected: Shader = OLD_SHADER if use_old else (NEW_SHADER if case=="B_full_shader" else SPECIALIZED)
		if not _switch(material,selected,params):
			err="shader rebind failed"
			break
		vp.scaling_3d_scale=.75 if case=="C_75pct" else original_scale
		terrain.visible=case!="D_no_terrain" and original_visibility
		game.status.text="Regresyon: "+case+" | ölçüm"
		var warm_start:=Time.get_ticks_usec()
		var warm_frames:=0
		while warm_frames<8 or (not short_ci and Time.get_ticks_usec()-warm_start<3000000):
			await game.get_tree().process_frame
			warm_frames+=1
			if not game.get_window().has_focus():
				focus_false_frames += 1
			if canceled:
				err="canceled"
				break
		if not err.is_empty():
			break
		if short_ci and case in ["A_specialized","B_full_shader","A_repeat"]:
			for capture in range(2):
				await game.get_tree().process_frame
				await RenderingServer.frame_post_draw
				var shot := vp.get_texture().get_image()
				var key := "%s_%d" % [case,capture]
				shots[key]=shot
				if not shot_dir.is_empty():
					shot.save_png(shot_dir.path_join(key+".png"))
		var intervals:=PackedFloat64Array()
		var cpu:=PackedFloat64Array()
		var gpu:=PackedFloat64Array()
		var draw:=PackedFloat64Array()
		var primitives:=PackedFloat64Array()
		var start:=Time.get_ticks_usec()
		var last:=start
		while intervals.size()<8 or (not short_ci and Time.get_ticks_usec()-start<7000000 and intervals.size()<1800):
			await game.get_tree().process_frame
			var now:=Time.get_ticks_usec()
			intervals.append(float(now-last)/1000.0)
			last=now
			if not short_ci and intervals.size()%30==0:
				game.status.text="%s | %d FPS | %.1f/7 sn" % [case,Engine.get_frames_per_second(),float(now-start)/1000000.0]
			var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			if is_finite(c) and c>0.0:
				cpu.append(c)
			if is_finite(g) and g>0.0:
				gpu.append(g)
			draw.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
			primitives.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			if not game.get_window().has_focus():
				focus_false_frames += 1
			if canceled or vp.get_visible_rect().size!=original_size or game.camera.global_transform!=original_pose or game.player.global_position!=original_player or game.camera.far!=original_far or Engine.max_fps!=original_fps or DisplayServer.window_get_vsync_mode()!=original_vsync:
				err="conditions changed"
				break
		if not err.is_empty():
			break
		var frame:=stats(intervals)
		var row: Dictionary={"case":case,"scale":vp.scaling_3d_scale,"terrain_visible":terrain.visible,"frame":frame,"fps":1000.0/float(frame["mean_ms"]),"render_cpu":stats(cpu),"render_gpu":stats(gpu),"draw_calls":stats(draw),"primitives":stats(primitives),"frame_ms":Array(intervals),"render_cpu_ms":Array(cpu),"render_gpu_ms":Array(gpu)}
		report["cases"].append(row)
		print("TF_REGRESSION_CASE ",case," frames=",intervals.size()," gpu_samples=",gpu.size())
	# Always restore the exact reference state even after a rejected case.
	var restored:=_switch(material,SPECIALIZED,params)
	if short_ci and ui_layer != null:
		ui_layer.show()
	if short_ci:
		var aa:=_pixel_diff(shots.get("A_specialized_0"),shots.get("A_specialized_1"))
		var bb:=_pixel_diff(shots.get("B_full_shader_0"),shots.get("B_full_shader_1"))
		var aba:=_pixel_diff(shots.get("A_specialized_1"),shots.get("A_repeat_1"))
		var ab:=_pixel_diff(shots.get("A_specialized_1"),shots.get("B_full_shader_1"))
		report["pixel_diffs"]={"same_a":aa,"same_b":bb,"repeat_a":aba,"cross_shader":ab}
		print("TF_PIXEL_DIAGNOSTICS ",JSON.stringify(report["pixel_diffs"]))
		var parity: bool = aa.exact and bb.exact and aba.exact and ab.exact
		report["pixel_exact"]=parity
		if not parity:
			err="capture unstable or procedural pixel parity failed"
		else:
			print("TF_RECOVERY_PIXEL_EXACT")
	report["focus_false_frames"]=focus_false_frames
	report["specialized_sha256"]=FileAccess.get_sha256("res://shaders/world_surface_procedural.gdshader")
	vp.scaling_3d_scale=original_scale
	terrain.visible=original_visibility
	RenderingServer.viewport_set_measure_render_time(rid,false)
	game.set_process(original_process)
	game.set_process_input(original_input)
	game.set_physics_process(original_physics)
	game.recorder.active=original_recording
	game.recorder.skip_next=true
	game.last_frame=0
	game.reset_touch()
	running=false
	report["restored"]=restored and game.camera.global_transform==original_pose and int(data.call("get_region_count"))==region_count and terrain.visible==original_visibility and vp.scaling_3d_scale==original_scale
	report["ok"]=err.is_empty() and report["restored"] and report["cases"].size()==9
	report["reason"]=err
	return report

static func _pixel_diff(a: Image, b: Image) -> Dictionary:
	if a==null or b==null or a.get_size()!=b.get_size():
		return {"exact":false,"reason":"missing/mismatched image"}
	var x:=a.duplicate() as Image
	var y:=b.duplicate() as Image
	x.convert(Image.FORMAT_RGBA8)
	y.convert(Image.FORMAT_RGBA8)
	var ax:=x.get_data()
	var by:=y.get_data()
	var changed:=0
	var peak:=0
	var sum:=0
	for i in range(0,ax.size(),4):
		var different:=false
		for c in range(4):
			var delta:=absi(int(ax[i+c])-int(by[i+c]))
			peak=maxi(peak,delta)
			sum+=delta
			different=different or delta!=0
		if different:
			changed+=1
	return {"exact":a.get_data()==b.get_data(),"changed_pixels":changed,"total_pixels":ax.size()/4,"max_rgba8_delta":peak,"mean_rgba8_delta":float(sum)/ax.size()}
