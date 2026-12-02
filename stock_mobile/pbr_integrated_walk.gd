extends "res://pbr_visibility_walk.gd"

const PStatic=preload("res://pbr_integrated_static.gdshader")
const PAtlas=preload("res://pbr_integrated_atlas.gdshader")
const PM1=preload("res://pbr_register_m1_static.gdshader")
const PN2=preload("res://pbr_bandwidth_n2_static.gdshader")
var p_button: Button
var p_running:=false
var p_interrupted:=false
var p_capture_index:=0
var p_ci:=false
var p_progress: Label
var p_progress_layer: CanvasLayer
var p_progress_step:=0

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	p_button=_button(render_button.get_parent(),"PBR derin GPU testi",run_p)
	p_button.disabled=not k4_verified
	if OS.get_environment("STOCK_P1_CI")=="1":
		run_p.call_deferred()

func _notification(what: int) -> void:
	super._notification(what)
	if p_running and what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		p_interrupted=true

func start() -> void:
	super.start()
	if running and is_instance_valid(p_button):
		p_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(p_button):
		p_button.disabled=not k4_verified

func _p_apply(id: String, atlas: bool=false) -> void:
	static_enabled=true
	slim_enabled=id!="original"
	surface_enabled=id!="original"
	albedo_only=false
	atlas_enabled=atlas
	exact_enabled=id not in ["original","packed"]
	exact_variant="k4"
	exact_probe=null
	if id=="m1":
		exact_probe=PM1
	elif id=="n2":
		exact_probe=PN2
	elif id in ["combined","integrated"]:
		exact_probe=PAtlas if atlas else PStatic
	var target:=2 if id in ["bounds","integrated"] else 0
	if bounds_enabled!=bool(target&2) or batch_enabled or not strips_requested:
		_o_apply(target)
	terrain.visible=id!="hidden"
	_apply_material()
	# Set material scalar inputs on EVERY transition, not just atlas branch.
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	terrain.material.set_shader_param("grass_depth_m",0.012)
	if surface_enabled:
		terrain.material.set_shader_param("raw_surface",surface_texture)
		terrain.material.set_shader_param("raw_metal_constant",0.0)
	else:
		terrain.material.set_shader_param("grass_arm",grass_arm)

func _p_binding(id: String) -> Dictionary:
	var actual: Variant=terrain.material.get_shader_param("raw_surface" if surface_enabled else "grass_arm")
	var expected: Texture2D=surface_texture if surface_enabled else grass_arm
	var tex_ok: bool=actual is Texture2D and actual.get_rid()==expected.get_rid()
	var uv: Variant=terrain.material.get_shader_param("grass_uv_per_meter")
	var depth: Variant=terrain.material.get_shader_param("grass_depth_m")
	var ok: bool=tex_ok and uv!=null and depth!=null and absf(float(uv)-.4)<.00001 and absf(float(depth)-.012)<.00001 and (not exact_enabled or exact_applied)
	return {"mode":id,"texture_ok":tex_ok,"uv":uv,"depth":depth,"hash":grass_shader.code.sha256_text(),"ok":ok}

func _p_progress_text(message: String) -> void:
	if not is_instance_valid(p_progress):
		return
	p_progress_step+=1
	p_progress.text="GPU testi · %d · %s\nOtomatik ölçüm · hareket gerekmez"%[p_progress_step,message]
	p_progress.show()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	p_progress.hide()

func _p_capture(id: String) -> Dictionary:
	await _p_progress_text("Görüntü: "+id)
	# Capture the first post-settle frame for evidence; never discard a mismatch
	# without logging it. Stable frame requires two consecutive byte-identical
	# captures; no UI changes or readback in timing interval.
	await _settle()
	var first:=await _image()
	var previous:=first
	var stable:=false
	var transitions: Array[Dictionary]=[]
	for i in range(8):
		await RenderingServer.frame_post_draw
		var next:=await _image()
		var d:=_diff(previous,next)
		transitions.append(d)
		previous=next
		if int(d.get("max_delta",999))==0:
			stable=true
			break
	var result: Dictionary={"first":first,"image":previous,"stable":stable,"transitions":transitions}
	var binding:=_p_binding(id)
	result["binding"]=binding
	print("STOCK_P_CAPTURE ",JSON.stringify({"mode":id,"stable":stable,"transitions":transitions,"binding":binding}))
	if p_ci:
		DirAccess.make_dir_recursive_absolute("res://p_evidence")
		var prefix: String="res://p_evidence/%03d_%s"%[p_capture_index,id]
		first.save_png(prefix+"_first.png")
		previous.save_png(prefix+"_stable.png")
	p_capture_index+=1
	return result

func _p_sample(rid: RID) -> Dictionary:
	await _settle()
	var warm:=10 if p_ci else 45
	var samples:=12 if p_ci else 90
	for i in range(warm):
		await RenderingServer.frame_post_draw
	var g: Array[float]=[]
	var c: Array[float]=[]
	var wall: Array[float]=[]
	var physics: Array[float]=[]
	var draws: Array[float]=[]
	var prim: Array[float]=[]
	var last:=Time.get_ticks_usec()
	for i in range(samples):
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		wall.append(float(now-last)/1000.0)
		last=now
		var gt:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var ct:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
		if is_finite(gt) and gt>0.0:
			g.append(gt)
		if is_finite(ct) and ct>0.0:
			c.append(ct)
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prim.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	return {"gpu":_k5_stats(g),"cpu":_k5_stats(c),"frame":_k5_stats(wall),"physics":_k5_stats(physics),"gpu_samples_ms":g,"frame_samples_ms":wall,"draws":diagnostic._avg(draws),"primitives":diagnostic._avg(prim),"gpu_complete":g.size()==samples}

func run_p() -> void:
	if running or native_active or diagnostic.active:
		return
	p_ci=OS.get_environment("STOCK_P1_CI")=="1"
	if not k4_verified or not _build_surface() or not _build_bounds() or not _build_atlas():
		status.text="PBR derin test: kaynak doğrulama başarısız"
		if p_ci:
			get_tree().quit(1)
		return
	native_active=true
	p_running=true
	p_interrupted=false
	p_capture_index=0
	p_progress_step=0
	p_progress_layer=CanvasLayer.new()
	add_child(p_progress_layer)
	p_progress=Label.new()
	p_progress.position=Vector2(12,12)
	p_progress.add_theme_color_override("font_shadow_color",Color.BLACK)
	p_progress.add_theme_constant_override("shadow_offset_x",2)
	p_progress.add_theme_constant_override("shadow_offset_y",2)
	p_progress_layer.add_child(p_progress)
	p_progress.hide()
	stick.reset()
	var panel:=hud.get_parent().get_parent() as Control
	var saved_panel:=panel.visible
	var saved_stick: bool=stick.visible
	var saved_pose:=camera.global_transform
	var vp:=get_viewport()
	var rid:=vp.get_viewport_rid()
	var cap:=Engine.max_fps
	var sync:=DisplayServer.window_get_vsync_mode()
	var scale:=vp.scaling_3d_scale
	var saved_mask:=int(batch_enabled)+2*int(bounds_enabled)+4*int(not strips_requested)
	var saved_exact:=exact_enabled
	var saved_variant:=exact_variant
	var saved_static:=static_enabled
	var saved_slim:=slim_enabled
	var saved_surface:=surface_enabled
	var saved_albedo:=albedo_only
	var saved_atlas:=atlas_enabled
	var saved_visible:=terrain.visible
	panel.hide()
	stick.hide()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var failure: Array[String]=[]
	var candidates: Array[String]=["packed","k4","m1","n2","bounds","combined","integrated"]
	var accepted: Dictionary={}
	for id in candidates:
		accepted[id]=true
	# Three poses on device; CI also exercises region seams and world corner.
	var poses: Array[int]=[0,5,1]
	if p_ci:
		poses.append(3)
	for pose in poses:
		_o_pose(pose)
		_p_apply("original")
		var ref:=await _p_capture("original")
		if not ref.stable or not ref.binding.ok:
			failure.append("reference unstable/binding: "+str(pose))
		for id in candidates:
			if p_interrupted and not p_ci:
				break
			_p_apply(id)
			var got:=await _p_capture(id)
			var d:=_diff(ref.image,got.image)
			var initial:=_diff(ref.first,got.first)
			d.merge({"mode":id,"pose":pose,"stable":got.stable,"binding":got.binding,"first_delta":initial.get("max_delta",999)})
			visuals.append(d)
			print("STOCK_P_VISUAL ",JSON.stringify(d))
			accepted[id]=bool(accepted[id]) and bool(ref.stable) and bool(ref.binding.ok) and bool(got.stable) and bool(got.binding.ok) and int(d.get("max_delta",999))<=1 and int(initial.get("max_delta",999))<=1
		if p_interrupted and not p_ci:
			failure.append("focus lost")
			break
		_p_apply("original")
		var returned:=await _p_capture("original_return")
		var control:=_diff(ref.image,returned.image)
		print("STOCK_P_ABA ",JSON.stringify({"pose":pose,"diff":control,"stable":returned.stable,"binding":returned.binding}))
		if int(control.get("max_delta",999))!=0 or not returned.stable or not returned.binding.ok:
			failure.append("reference A/B/A mismatch: "+str(pose))
		if p_interrupted and not p_ci:
			failure.append("focus lost")
			break
	# Only measure full-quality candidates that passed EVERY capture.
	# Lower resolution probe is diagnostic, never a selectable quality mode.
	var ids: Array[String]=["original"]
	for id in candidates:
		if accepted[id]:
			ids.append(id)
	var timing_poses: Array[int]=[0,5]
	if failure.is_empty() and bool(accepted["packed"]) and bool(accepted["k4"]):
		for pose in timing_poses:
			_o_pose(pose)
			for round_index in range(2):
				var order: Array[String]=ids.duplicate()
				if round_index==1:
					order.reverse()
				for id in order:
					if p_interrupted and not p_ci:
						break
					_p_apply(id)
					await _p_progress_text("Ölçüm: "+id+" · konum "+str(pose)+" · tur "+str(round_index+1))
					await _settle()
					var r:=await _p_sample(rid)
					r.merge({"mode":id,"pose":pose,"round":round_index,"scale":vp.scaling_3d_scale,"binding":_p_binding(id),"native":terrain.get_meta("stock_native_stats",{}).duplicate(true)})
					rows.append(r)
					print("STOCK_P_GPU ",JSON.stringify(r))
			# Controlled resolution sensitivity and hidden terrain, not used for winner.
			for probe in ["scale_100","scale_0875","scale_075","scale_050","hidden"]:
				if p_interrupted and not p_ci:
					break
				_p_apply("hidden" if probe=="hidden" else "k4")
				var factor: float={"scale_100":1.0,"scale_0875":.875,"scale_075":.75,"scale_050":.5,"hidden":1.0}[probe]
				vp.scaling_3d_scale=scale*factor
				await _p_progress_text("Teşhis: "+probe)
				await _settle()
				var r:=await _p_sample(rid)
				r.merge({"mode":probe,"pose":pose,"diagnostic_only":true,"scale":vp.scaling_3d_scale})
				rows.append(r)
				print("STOCK_P_GPU ",JSON.stringify(r))
				vp.scaling_3d_scale=scale
	else:
		failure.append("packed/K4 baseline quality gate failed")
	if p_interrupted and not p_ci:
		failure.append("focus lost")
	# Candidate failure is evidence; baseline failure blocks the package.
	var complete: bool=failure.is_empty() and rows.size()==timing_poses.size()*(ids.size()*2+5)
	var result: Dictionary={"schema":"terrain3d-p2-device-v1","complete":complete,"failure":failure,"accepted":accepted,"rows":rows,"visuals":visuals,"device":OS.get_model_name(),"gpu_adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"ci_software":p_ci,"viewport":[vp.size.x,vp.size.y],"scale":scale,"gpu_timestamps_complete":complete and rows.all(func(row: Dictionary) -> bool: return bool(row.get("gpu_complete",false))),"mesh_lods":terrain.mesh_lods,"mesh_size":terrain.mesh_size,"far":camera.far,"collision_mode":terrain.collision_mode,"note":"Viewport GPU time, not isolated terrain. Scale probe and hidden terrain are diagnostic only. No automatic winner."}
	RenderingServer.viewport_set_measure_render_time(rid,false)
	vp.scaling_3d_scale=scale
	Engine.max_fps=cap
	DisplayServer.window_set_vsync_mode(sync)
	camera.global_transform=saved_pose
	terrain.visible=saved_visible
	_o_apply(saved_mask)
	exact_probe=null
	exact_enabled=saved_exact
	exact_variant=saved_variant
	static_enabled=saved_static
	slim_enabled=saved_slim
	surface_enabled=saved_surface
	albedo_only=saved_albedo
	atlas_enabled=saved_atlas
	_apply_material()
	p_progress_layer.queue_free()
	p_progress=null
	panel.visible=saved_panel
	stick.visible=saved_stick
	native_active=false
	p_running=false
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_P2_GPU.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	copy_button.disabled=false
	status.text="Derin GPU test: "+str(rows.size())+" ölçüm · JSON kopyala" if complete else "Derin GPU test eksik · JSON kopyala"
	print("STOCK_P_READY ",JSON.stringify({"complete":complete,"accepted":accepted,"failure":failure,"rows":rows.size(),"visuals":visuals.size()}))
	if p_ci:
		get_tree().quit(0 if complete else 1)
