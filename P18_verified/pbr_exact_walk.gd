extends "res://collision_prefetch_walk.gd"

const ExactStatic=preload("res://pbr_exact_static.gdshader")
const ExactAtlas=preload("res://pbr_exact_atlas.gdshader")
const ProbeK2Static=preload("res://pbr_exact_probe_k2_static.gdshader")
const ProbeK2Atlas=preload("res://pbr_exact_probe_k2_atlas.gdshader")
const ProbeK4Static=preload("res://pbr_exact_probe_k4_static.gdshader")
const ProbeK4Atlas=preload("res://pbr_exact_probe_k4_atlas.gdshader")
const ProbeRefStatic=preload("res://slim_raw_surface_static.gdshader")
const ProbeRefAtlas=preload("res://slim_raw_surface_atlas.gdshader")
const EXACT_ROOT="res://grass_ground/pbr_exact/"
var exact_enabled:=false
var exact_applied:=false
var exact_button: Button
var exact_info: Dictionary={}
var exact_verified:=false
var exact_ci:=false
var exact_probe: Shader
var exact_variant:="k3"
var k3_verified:=false
var k4_verified:=false
var k5_button: Button
var k5_active:=false
var k5_interrupted:=false

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	exact_button=_button(render_button.get_parent(),"PBR hızlı: kapalı",_toggle_exact)
	# New package starts with the fully featured candidate. If any resource
	# fails its guard, leave the original full PBR material untouched.
	exact_ci=OS.get_environment("STOCK_GRASS_SMOKE")=="1"
	if static_verified.get("ok",false) and _build_surface():
		# The packed path already passed exact image checks in earlier CI.
		# Only accept the aggressive variant when this package's own smoke
		# has explicitly passed. Device retains manual original fallback.
		var marker:=FileAccess.get_file_as_string(EXACT_ROOT+"fast_path_verified.txt").strip_edges() if FileAccess.file_exists(EXACT_ROOT+"fast_path_verified.txt") else ""
		var k3_marker:="k3:"+ExactStatic.code.sha256_text()+":"+ExactAtlas.code.sha256_text()
		var k4_marker:="k4:"+ProbeK4Static.code.sha256_text()+":"+ProbeK4Atlas.code.sha256_text()
		k3_verified=marker.split("\n").has(k3_marker)
		k4_verified=marker.split("\n").has(k4_marker)
		exact_verified=k3_verified or k4_verified
		exact_variant="k3" if k3_verified else "k4"
		exact_enabled=exact_verified
		static_enabled=true
		surface_enabled=true
		slim_enabled=true
		albedo_only=false
		surface_button.text="PBR tek yüzey: açık"
		slim_button.text="GPU hafif shader: açık"
		_apply_material()
		exact_button.text="PBR "+exact_variant.to_upper() if exact_enabled else "PBR hızlı: doğrulanmadı"
		exact_button.disabled=not exact_verified
	else:
		exact_button.disabled=true
	k5_button=_button(render_button.get_parent(),"PBR GPU A/B testi",run_k5_ab)
	k5_button.disabled=not (k3_verified and k4_verified)
	if OS.get_environment("STOCK_K5_AB_CI")=="1":
		run_k5_ab.call_deferred()

func _build_surface() -> bool:
	if is_instance_valid(surface_texture):
		return true
	if not static_verified.get("ok",false) or RenderingServer.get_current_rendering_method()!="mobile" or terrain.assets.get_texture_count()!=1:
		return false
	var rd:=RenderingServer.get_rendering_device()
	if rd==null or not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
		return false
	var path:=EXACT_ROOT+"surface.res"
	var decoded: Variant=JSON.parse_string(FileAccess.get_file_as_string(EXACT_ROOT+"manifest.json"))
	if not decoded is Dictionary:
		return false
	var m: Dictionary=decoded
	if not m.get("all_mips_verified",false) or float(m.get("metal_constant",-1))!=0.0 or int(m.get("bytes",0))!=5592404:
		return false
	if FileAccess.get_sha256(path)!=m.get("surface_sha256","") or FileAccess.get_sha256(ROOT+"normal_rough.png")!=m.get("normal_sha256","") or FileAccess.get_sha256(ROOT+"ao_rough_metal.png")!=m.get("arm_sha256",""):
		return false
	var image:=ResourceLoader.load(path,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
	if image==null or image.get_format()!=Image.FORMAT_RGBA8 or image.get_size()!=Vector2i(1024,1024) or not image.has_mipmaps():
		return false
	# Compare the offline data against the actual original runtime mip
	# images in CI. The phone never does the per-texel verification loop.
	if OS.get_environment("STOCK_GRASS_SMOKE")=="1":
		var asset: Terrain3DTextureAsset=terrain.assets.get_texture_asset(0)
		var n:=asset.normal_texture.get_image()
		var a:=grass_arm.get_image()
		n.convert(Image.FORMAT_RGBA8)
		a.convert(Image.FORMAT_RGBA8)
		var nb:=n.get_data()
		var ab:=a.get_data()
		var pb:=image.get_data()
		if nb.size()!=pb.size() or ab.size()!=pb.size():
			return false
		for i in range(0,pb.size(),4):
			if pb[i]!=nb[i] or pb[i+1]!=nb[i+1] or pb[i+2]!=ab[i] or pb[i+3]!=nb[i+3] or ab[i+2]!=0:
				push_error("STOCK_GRASS_FAIL offline PBR mip mismatch")
				return false
		print("STOCK_EXACT_RUNTIME_MIPS bytes=",pb.size())
	var tex:=ImageTexture.create_from_image(image)
	if tex==null or not tex.get_rid().is_valid():
		return false
	surface_texture=tex
	surface_info={"ok":true,"codec":"raw","bytes":5592404,"metal_constant":0.0,"all_mips_verified":true,"fragment_fetches":3,"offline_baked":true}
	exact_info=m
	print("STOCK_RAW_SURFACE_READY ",JSON.stringify(surface_info))
	return true

func _apply_material() -> void:
	exact_applied=false
	if not exact_enabled or not static_enabled or not surface_enabled or albedo_only or not is_instance_valid(surface_texture):
		super._apply_material()
		shader_guard["exact_pbr"]=false
		return
	var use_atlas:=atlas_enabled and is_instance_valid(atlas_texture)
	var selected: Shader=ExactAtlas if use_atlas else ExactStatic
	if exact_variant=="k4":
		selected=ProbeK4Atlas if use_atlas else ProbeK4Static
	if is_instance_valid(exact_probe):
		selected=exact_probe
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("raw_surface",surface_texture)
	terrain.material.set_shader_param("raw_metal_constant",surface_info.metal_constant)
	if use_atlas:
		terrain.material.set_shader_param("dense_rf_atlas",atlas_texture)
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	terrain.material.set_shader_param("grass_depth_m",0.012)
	exact_applied=is_instance_valid(grass_shader) and grass_shader.code.sha256_text()==selected.code.sha256_text()
	shader_guard={"ok":true,"profile":"grass_ground_pbr_all_maps","shader_sha256":grass_shader.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"static_rf":true,"dense_atlas":use_atlas,"raw_surface":true,"slim_shader":true,"matte_albedo":false,"exact_pbr":true,"surface_info":surface_info.duplicate(true),"parallax_zero_skip":exact_variant=="k4","height_sample_zero_skip":true,"uv_exact_reuse":false,"parallax_math_preserved":true,"exact_variant":exact_variant}
	status.text="Tam PBR hızlı · bütün haritalar · aynı parallax"
	if is_instance_valid(material_button):
		material_button.text="Yalnız albedoya geç"

func _toggle_exact() -> void:
	if running or native_active or diagnostic.active:
		return
	if not exact_verified:
		return
	if not exact_enabled and not _build_surface():
		status.text="PBR hızlı kaynak doğrulaması başarısız."
		return
	if not exact_enabled:
		exact_variant="k3" if k3_verified else "k4"
		exact_enabled=true
	elif exact_variant=="k3" and k4_verified:
		exact_variant="k4"
	else:
		exact_enabled=false
	# A/B toggle stays full PBR; disabling the packed surface is separate.
	surface_enabled=true
	slim_enabled=true
	static_enabled=true
	albedo_only=false
	static_button.text="Statik GPU: açık"
	slim_button.text="GPU hafif shader: açık"
	surface_button.text="PBR tek yüzey: açık"
	exact_button.text="PBR "+exact_variant.to_upper() if exact_enabled else "PBR güvenli"
	_apply_material()

func _toggle_surface() -> void:
	if running or native_active or diagnostic.active:
		return
	if exact_enabled:
		exact_enabled=false
		exact_button.text="PBR hızlı: kapalı"
	super._toggle_surface()

func _toggle_static() -> void:
	if running or native_active or diagnostic.active:
		return
	exact_enabled=false
	exact_button.text="PBR hızlı: kapalı"
	super._toggle_static()

func start() -> void:
	super.start()
	if running and is_instance_valid(exact_button):
		exact_button.disabled=true
	if running and is_instance_valid(k5_button):
		k5_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(exact_button):
		exact_button.disabled=not exact_verified or not is_instance_valid(surface_texture)
	if is_instance_valid(k5_button):
		k5_button.disabled=not (k3_verified and k4_verified)

func _smoke() -> void:
	if not _build_surface() or not _build_atlas():
		push_error("STOCK_GRASS_FAIL exact PBR resource guard")
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	static_enabled=true
	albedo_only=false
	var passed:=true
	var k4_passed:=true
	var k2_reproduced:=true
	var clone_static:=Shader.new()
	clone_static.code=ProbeRefStatic.code+"\n// independent reference control\n"
	var clone_atlas:=Shader.new()
	clone_atlas.code=ProbeRefAtlas.code+"\n// independent reference control\n"
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(256,256,PI*.25),Vector3(3,3,PI)]
	for use_atlas in [false,true]:
		atlas_enabled=use_atlas
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			exact_enabled=false
			surface_enabled=false
			slim_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			surface_enabled=true
			slim_enabled=true
			_apply_material()
			await _settle()
			var packed:=await _image()
			var safe_diff:=_diff(original,packed)
			safe_diff["atlas"]=use_atlas
			print("STOCK_PACKED_DEFAULT_VISUAL ",JSON.stringify(safe_diff))
			if int(safe_diff.get("max_delta",999))>1:
				push_error("STOCK_GRASS_FAIL packed default visual mismatch")
				get_tree().quit(1)
				return
			# Same material binding path as the candidate, reference shader body.
			exact_enabled=true
			exact_probe=clone_atlas if use_atlas else clone_static
			_apply_material()
			await _settle()
			var control:=await _image()
			var control_diff:=_diff(packed,control)
			control_diff["atlas"]=use_atlas
			control_diff["applied"]=exact_applied
			print("STOCK_K3_BINDING_CONTROL ",JSON.stringify(control_diff))
			if int(control_diff.get("max_delta",999))!=0 or not exact_applied:
				push_error("STOCK_GRASS_FAIL K3 reference binding mismatch")
				get_tree().quit(1)
				return
			# Reproduce K2 in the identical frame, resources and binding path.
			exact_probe=ProbeK2Atlas if use_atlas else ProbeK2Static
			_apply_material()
			await _settle()
			var old_diff:=_diff(packed,await _image())
			old_diff["atlas"]=use_atlas
			old_diff["applied"]=exact_applied
			print("STOCK_K3_K2_REPRO ",JSON.stringify(old_diff))
			k2_reproduced=k2_reproduced and int(old_diff.get("max_delta",0))>1 and exact_applied
			# K3 skips height only; K4 skips height and zero-weight vector math.
			exact_probe=null
			for variant in ["k3","k4"]:
				exact_variant=variant
				_apply_material()
				await _settle()
				var candidate:=await _image()
				var branch_diff:=_diff(packed,candidate)
				branch_diff["atlas"]=use_atlas
				branch_diff["variant"]=variant
				print("STOCK_K3_PACKED_PARITY ",JSON.stringify(branch_diff))
				var diff:=_diff(original,candidate)
				diff["atlas"]=use_atlas
				diff["variant"]=variant
				diff["applied"]=exact_applied
				print("STOCK_EXACT_PBR_VISUAL ",JSON.stringify(diff))
				var valid: bool=int(diff.get("max_delta",999))<=1 and int(branch_diff.get("max_delta",999))<=1 and exact_applied
				if variant=="k3":
					passed=passed and valid
				else:
					k4_passed=k4_passed and valid

	exact_enabled=false
	surface_enabled=false
	slim_enabled=false
	atlas_enabled=false
	_apply_material()
	# Reject, rather than silently relax, the candidate's visual gate.
	# The verified packed path is still a valid usable package.
	print("STOCK_K3_DECISION ",JSON.stringify({"k2_reproduced_all":k2_reproduced,"k3_accepted":passed,"k4_accepted":k4_passed}))
	if passed or k4_passed:
		# Prefer the conservative K3 when both qualify; speed needs device measurement.
		exact_variant="k3" if passed else "k4"
		var f:=FileAccess.open(EXACT_ROOT+"fast_path_verified.txt",FileAccess.WRITE)
		if f==null:
			push_error("STOCK_GRASS_FAIL fast path marker")
			get_tree().quit(1)
			return
		var markers:=PackedStringArray()
		if passed:
			markers.append("k3:"+ExactStatic.code.sha256_text()+":"+ExactAtlas.code.sha256_text())
		if k4_passed:
			markers.append("k4:"+ProbeK4Static.code.sha256_text()+":"+ProbeK4Atlas.code.sha256_text())
		f.store_string("\n".join(markers))
		f.close()
		print("STOCK_EXACT_PBR_ACCEPTED ",exact_variant)
	else:
		print("STOCK_EXACT_PBR_REJECTED")
	print("STOCK_EXACT_PBR_READY")
	panel.show()
	stick.show()
	await super._smoke()


func _notification(what: int) -> void:
	super._notification(what)
	if k5_active and what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		k5_interrupted=true

func _k5_stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"n":0,"mean_ms":null,"p50_ms":null,"p95_ms":null,"max_ms":null}
	var ordered: Array[float]=values.duplicate()
	ordered.sort()
	return {"n":values.size(),"mean_ms":float(diagnostic._avg(values)),"p50_ms":_percentile(ordered,.5),"p95_ms":_percentile(ordered,.95),"max_ms":ordered[-1]}

func run_k5_ab() -> void:
	var test_ci:=OS.get_environment("STOCK_K5_AB_CI")=="1"
	if running or native_active or diagnostic.active:
		return
	if not (k3_verified and k4_verified) or not _build_surface():
		status.text="GPU A/B: K3/K4 doğrulama gerekli"
		if test_ci:
			get_tree().quit(1)
		return
	native_active=true
	k5_active=true
	k5_interrupted=false
	stick.reset()
	var vp:=get_viewport()
	var rid:=vp.get_viewport_rid()
	var panel:=hud.get_parent().get_parent() as Control
	var saved_panel:=panel.visible
	var saved_stick: bool=stick.visible
	var saved_pose:=camera.global_transform
	var saved_cap:=Engine.max_fps
	var saved_sync:=DisplayServer.window_get_vsync_mode()
	var saved_exact:=exact_enabled
	var saved_variant:=exact_variant
	var saved_static:=static_enabled
	var saved_slim:=slim_enabled
	var saved_surface:=surface_enabled
	var saved_albedo:=albedo_only
	var saved_atlas:=atlas_enabled
	var saved_visible:=terrain.visible
	var saved_status:=status.text
	# No geometry, LOD, collision, texture resolution or viewport scaling changes.
	# Counterbalance case order at each pose; hidden terrain is a diagnostic only.
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5)]
	if test_ci:
		poses.resize(1)
	var orders: Array=[["original","packed","k3","k4","hidden"],["hidden","k4","k3","packed","original"]]
	if test_ci:
		orders.resize(1)
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var failure:=""
	var layer:=CanvasLayer.new()
	add_child(layer)
	var progress:=Label.new()
	progress.position=Vector2(12,12)
	progress.add_theme_color_override("font_shadow_color",Color.BLACK)
	progress.add_theme_constant_override("shadow_offset_x",2)
	progress.add_theme_constant_override("shadow_offset_y",2)
	layer.add_child(progress)
	panel.hide()
	stick.hide()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var total: int=poses.size()*orders.size()*5
	for pose_index in range(poses.size()):
		var pose: Vector3=poses[pose_index]
		_pose(pose.x,pose.y,pose.z)
		var reference: Image
		for round_index in range(orders.size()):
			for mode in orders[round_index]:
				if k5_interrupted and not test_ci:
					failure="application focus lost"
					break
				progress.text="GPU A/B  %02d/%02d"%[rows.size()+1,total]
				static_enabled=true
				atlas_enabled=saved_atlas
				albedo_only=false
				surface_enabled=mode!="original"
				slim_enabled=mode!="original"
				exact_enabled=mode in ["k3","k4"]
				exact_variant="k4" if mode=="k4" else "k3"
				terrain.visible=mode!="hidden"
				_apply_material()
				if exact_enabled and not exact_applied:
					failure="candidate shader not applied"
					break
				await _settle()
				# Image readback only before warmup; overlay hidden in comparison.
				if round_index==0 and mode!="hidden":
					progress.hide()
					var im:=await _image()
					progress.show()
					if mode=="original":
						reference=im
					else:
						var parity:=_diff(reference,im)
						parity["mode"]=mode
						parity["pose"]=pose_index
						visuals.append(parity)
						print("STOCK_K5_DEVICE_VISUAL ",JSON.stringify(parity))
						if int(parity.get("max_delta",999))>1:
							failure="device visual parity failed: "+str(mode)
							break
				var warm_frames:=4 if test_ci else 45
				var sample_frames:=8 if test_ci else 90
				for i in range(warm_frames):
					await RenderingServer.frame_post_draw
				var gpu: Array[float]=[]
				var cpu: Array[float]=[]
				var frame_times: Array[float]=[]
				var draws: Array[float]=[]
				var primitives: Array[float]=[]
				var last:=Time.get_ticks_usec()
				for i in range(sample_frames):
					await RenderingServer.frame_post_draw
					var now:=Time.get_ticks_usec()
					frame_times.append(float(now-last)/1000.0)
					last=now
					var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
					var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
					if is_finite(g) and g>0.0:
						gpu.append(g)
					if is_finite(c) and c>0.0:
						cpu.append(c)
					draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
					primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
				var row: Dictionary={"mode":mode,"pose":pose_index,"round":round_index,"gpu":_k5_stats(gpu),"render_cpu":_k5_stats(cpu),"frame":_k5_stats(frame_times),"gpu_samples_ms":gpu,"frame_samples_ms":frame_times,"draws_mean":diagnostic._avg(draws),"primitives_mean":diagnostic._avg(primitives),"shader_sha256":grass_shader.code.sha256_text(),"atlas":atlas_enabled,"terrain_visible":terrain.visible,"fps_cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode()}
				rows.append(row)
				print("STOCK_K5_CASE ",JSON.stringify(row))
			if not failure.is_empty():
				break
		if not failure.is_empty():
			break
	if k5_interrupted and not test_ci:
		failure="application focus lost"
	var complete: bool=rows.size()==total and failure.is_empty()
	var all_gpu:=complete
	for row in rows:
		all_gpu=all_gpu and int(row.gpu.n)==(8 if test_ci else 90)
	var result: Dictionary={"schema":"terrain3d-k5-device-ab-v1","complete":complete,"failure":failure,"gpu_timestamps_complete":all_gpu,"ci_software":test_ci,"device":OS.get_model_name(),"gpu_adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"viewport":[vp.size.x,vp.size.y],"scale_3d":vp.scaling_3d_scale,"mesh_size":terrain.mesh_size,"mesh_lods":terrain.mesh_lods,"camera_far":camera.far,"collision_mode":terrain.collision_mode,"cases":rows,"visuals":visuals,"notes":"Viewport GPU time, not isolated terrain pass. Hidden terrain is diagnostic, not exact subtraction. No automatic winner."}
	RenderingServer.viewport_set_measure_render_time(rid,false)
	Engine.max_fps=saved_cap
	DisplayServer.window_set_vsync_mode(saved_sync)
	camera.global_transform=saved_pose
	terrain.visible=saved_visible
	exact_enabled=saved_exact
	exact_variant=saved_variant
	static_enabled=saved_static
	slim_enabled=saved_slim
	surface_enabled=saved_surface
	albedo_only=saved_albedo
	atlas_enabled=saved_atlas
	_apply_material()
	status.text=saved_status
	layer.queue_free()
	panel.visible=saved_panel
	stick.visible=saved_stick
	k5_active=false
	native_active=false
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_K5_GPU_AB.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	copy_button.disabled=false
	status.text="GPU A/B: "+str(rows.size())+"/"+str(total)+" · JSON kopyala" if complete else "GPU A/B eksik: "+failure+" · JSON kopyala"
	print("STOCK_K5_READY ",JSON.stringify({"complete":complete,"cases":rows.size(),"visuals":visuals.size(),"gpu_timestamps_complete":all_gpu,"ci_software":test_ci,"failure":failure}))
	if test_ci:
		get_tree().quit(0 if complete else 1)
