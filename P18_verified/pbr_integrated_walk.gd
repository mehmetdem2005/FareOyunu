extends "res://pbr_visibility_walk.gd"

const PStatic=preload("res://pbr_integrated_static.gdshader")
const PAtlas=preload("res://pbr_integrated_atlas.gdshader")
const PM1=preload("res://pbr_register_m1_static.gdshader")
const PN2=preload("res://pbr_bandwidth_n2_static.gdshader")
const PCost=preload("res://pbr_integrated_cost.gd")
const PFragment=preload("res://pbr_integrated_fragment_variants.gd")
const PPacing=preload("res://pbr_integrated_pacing.gd")
const P16Route=preload("res://p16_route_benchmark.gd")
const PQuality=preload("res://pbr_integrated_quality.gd")
var p7_shaders: Dictionary={}
var p6_shaders: Dictionary={}
var p6_height_texture: ImageTexture
var p6_height_bytes:=0
var p_button: Button
var p_running:=false
var p_interrupted:=false
var p_capture_index:=0
var p_ci:=false
var p_progress: Label
var p_progress_layer: CanvasLayer
var p_progress_step:=0
var p_menu: PanelContainer
var p_advanced: ScrollContainer
var p_advanced_button: Button
var p_resolution: Label
var p_size_events: Array[Dictionary]=[]
var p_ui_ready:=false
var p8_baked_active := false
var p9_bootstrap := false
var view_budget: Node
var view_button: Button
var fps_scale_button: Button

func _defer_grass_arm() -> bool:
	return p9_bootstrap

func _ready() -> void:
	# Intermediate shader states are never rendered; don't allocate their
	# standalone AO/roughness/metal texture when exact packed PBR will be used.
	p9_bootstrap = OS.get_environment("STOCK_GRASS_SMOKE") != "1" and OS.get_environment("STOCK_P9_EAGER_ARM") != "1"
	super._ready()
	p9_bootstrap = false
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	p_button=_button(render_button.get_parent(),"PBR derin GPU testi",run_p)
	p_button.disabled=not k4_verified
	if not exact_applied and not surface_enabled and not is_instance_valid(grass_arm):
		_apply_material()
	_p_rebuild_mobile_ui()
	view_budget=get_node_or_null("VisibilityBudget")
	if not is_instance_valid(view_budget) or (view_budget.mesh_chunk_samples==48 and view_budget.mesh_lod_levels==4):
		_p8_enable_verified_bounds()
	if is_instance_valid(view_budget):
		view_budget.terrain=terrain
		view_budget.camera=camera
		view_budget.apply_profile()
		var sun := get_node_or_null("Sun") as DirectionalLight3D
		if sun!=null: sun.shadow_enabled=false
		terrain.set_cast_shadows(0)
		profile_choice.hide()
		_refresh_view_button()
	if OS.get_environment("STOCK_P3_UI_CI")=="1":
		_p_ui_smoke.call_deferred()
	elif OS.get_environment("STOCK_P1_CI")=="1":
		run_p.call_deferred()

func _p8_enable_verified_bounds() -> void:
	# This packaged read-only map only. Generic editor terrain is unchanged.
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if not static_verified.get("cached_control", false) or sun == null or sun.shadow_enabled:
		return
	if terrain.mesh_size != 48 or terrain.mesh_lods != 4 or terrain.collision_mode != 1:
		return
	var data := P8ControlGuard.baked_bounds(terrain)
	if data.size() != 2048:
		return
	terrain.set_meta("mobile_tight_height_ranges", data)
	bounds_ready = true
	p8_baked_active = true
	_set_bounds(true)
	terrain.data.height_maps_changed.connect(_p8_invalidate_bounds)
	terrain.data.control_maps_changed.connect(_p8_invalidate_bounds)
	terrain.data.region_map_changed.connect(_p8_invalidate_bounds)

func _p8_invalidate_bounds() -> void:
	if not p8_baked_active:
		return
	p8_baked_active = false
	bounds_ready = false
	terrain.set_meta("stock_static_bounds_verified", false)
	_p8_fallback_bounds.call_deferred()

func _p8_fallback_bounds() -> void:
	if is_instance_valid(terrain):
		_set_bounds(false)
		terrain.remove_meta("mobile_tight_height_ranges")

func _p_rebuild_mobile_ui() -> void:
	# Preserve HUD -> VBox -> Panel ancestry used by all benchmark scenes.
	var v:=hud.get_parent() as VBoxContainer
	p_menu=v.get_parent() as PanelContainer
	var primary:=start_button.get_parent() as HBoxContainer
	var previous: Array[Node]=v.get_children()
	p_resolution=Label.new()
	p_resolution.add_theme_font_size_override("font_size",16)
	v.add_child(p_resolution)
	v.move_child(p_resolution,2)
	p_advanced_button=Button.new()
	p_advanced_button.text="Gelişmiş ayarlar ▾"
	p_advanced_button.custom_minimum_size.y=44
	p_advanced_button.pressed.connect(_p_toggle_advanced)
	v.add_child(p_advanced_button)
	p_advanced=ScrollContainer.new()
	p_advanced.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	p_advanced.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	p_advanced.follow_focus=true
	v.add_child(p_advanced)
	var options:=VBoxContainer.new()
	options.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	p_advanced.add_child(options)
	for node in previous:
		if node!=hud and node!=status and node!=primary and node!=p_button:
			node.reparent(options)
	# Important controls are above advanced menu, never inside scrolling content.
	v.move_child(p_button,v.get_child_count()-3)
	p_button.custom_minimum_size.y=48
	p_button.text="DERİN GPU TESTİ"
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x=0
	status.max_lines_visible=2
	for child in primary.get_children():
		if child is Button:
			child.custom_minimum_size.y=48
			child.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	fps_scale_button=_button(options,"",_cycle_fps_scale)
	_refresh_fps_scale_button()
	view_button=_button(options,"Örtülme: Kapalı",_toggle_view_occlusion)
	_button(options,"Örtülme A/B · stabilite kontrollü",run_p16_route)
	p_advanced.hide()
	p_ui_ready=true
	get_viewport().size_changed.connect(_p_layout)
	_p_layout()

func _refresh_fps_scale_button() -> void:
	if is_instance_valid(fps_scale_button):
		fps_scale_button.text="3B çözünürlük: %d%%" % roundi(get_viewport().scaling_3d_scale*100.0)

func _cycle_fps_scale() -> void:
	if running or native_active or p_running or diagnostic.active:
		return
	var vp:=get_viewport()
	var scale:=vp.scaling_3d_scale
	# Fixed scale: no per-frame adaptive controller or extra measurement.
	vp.scaling_3d_scale=0.85 if scale<0.80 else (1.0 if scale<0.95 else 0.75)
	_refresh_fps_scale_button()
	_p_layout()

func run_p16_route() -> void:
	if running or native_active or p_running or diagnostic.active:
		return
	var result: Dictionary=await P16Route.run(self)
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_P16_Route.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	copy_button.disabled=false
	status.text="Örtülme A/B tamam · JSON kopyala" if result.get("complete",false) else "Örtülme A/B eksik · JSON kopyala"
	if result.get("reference_drift_detected",false):
		status.text="Performans sapması: cihazı soğut · JSON kopyala"
	print("P16_ROUTE_RESULT ",report_text)

func _refresh_view_button() -> void:
	if is_instance_valid(view_button):
		view_button.text="Örtülme: Açık" if is_instance_valid(view_budget) and view_budget.occlusion_requested else "Örtülme: Kapalı"

func _toggle_view_occlusion() -> void:
	if running or native_active or p_running or diagnostic.active or not is_instance_valid(view_budget):
		return
	view_budget.set_occlusion_enabled(not view_budget.occlusion_requested)
	_refresh_view_button()

func _p_layout() -> void:
	if not p_ui_ready:
		return
	var screen:=get_viewport().get_visible_rect().size
	var width:=clampf(screen.x*.31,285.0,440.0)
	p_menu.custom_minimum_size.x=minf(width,screen.x-24.0)
	# Keep controls in a bounded top-left region; reserve bottom space.
	p_advanced.custom_minimum_size.y=clampf(screen.y*.26,80.0,230.0)
	p_resolution.text="%d × %d · ölçek %.2f"%[int(screen.x),int(screen.y),get_viewport().scaling_3d_scale]
	if p_running or running:
		p_size_events.append({"viewport":[screen.x,screen.y],"t_us":Time.get_ticks_usec()})
	# Shrink after collapses; container minimum size sets the true dimensions.
	p_menu.reset_size()

func _p_toggle_advanced() -> void:
	if native_active or running or diagnostic.active:
		return
	stick.reset()
	p_advanced.visible=not p_advanced.visible
	p_advanced_button.text="Gelişmiş ayarlar ▴" if p_advanced.visible else "Gelişmiş ayarlar ▾"
	_p_layout()

func _input(event: InputEvent) -> void:
	# Node._input runs before GUI dispatch. Never claim a NEW finger over UI.
	# Existing movement/look fingers still receive their release and drag.
	if p_ui_ready and event is InputEventScreenTouch and event.pressed:
		if p_menu.is_visible_in_tree() and p_menu.get_global_rect().has_point(event.position):
			return
	super._input(event)

func _p_ui_smoke() -> void:
	native_active=false
	var old:=get_window().size
	for requested in [Vector2i(960,540),Vector2i(1280,720),Vector2i(1812,894)]:
		get_window().size=requested
		await _settle()
		if p_advanced.visible:
			_p_toggle_advanced()
		await _settle()
		var screen:=get_viewport().get_visible_rect()
		var button:=p_button.get_global_rect()
		var panel:=p_menu.get_global_rect()
		var joy:=Rect2(Vector2(31,screen.size.y-179),Vector2(148,148))
		var collapsed_ok:=screen.encloses(panel) and panel.encloses(button) and not button.intersects(joy) and p_button.is_visible_in_tree()
		_p_toggle_advanced()
		await _settle()
		var scroll:=p_advanced.get_global_rect()
		var expanded_ok:=screen.encloses(scroll) and screen.encloses(p_button.get_global_rect()) and p_advanced.get_v_scroll_bar().max_value>p_advanced.get_v_scroll_bar().page
		# Simulate touch on the former overlapping lower menu region.
		stick.reset()
		var event:=InputEventScreenTouch.new()
		event.index=11
		event.pressed=true
		event.position=scroll.get_center()
		_input(event)
		var routed: bool=stick.finger==-1 and stick.look_finger==-1
		_p_toggle_advanced()
		await _settle()
		stick.reset()
		event.position=Vector2(105,screen.size.y-105)
		_input(event)
		var joystick_ok: bool=stick.finger==11
		event.pressed=false
		_input(event)
		joystick_ok=joystick_ok and stick.finger==-1
		print("STOCK_P3_UI ",JSON.stringify({"requested":[requested.x,requested.y],"viewport":[screen.size.x,screen.size.y],"collapsed":collapsed_ok,"expanded":expanded_ok,"touch_routed":routed,"joystick":joystick_ok}))
		if not collapsed_ok or not expanded_ok or not routed or not joystick_ok:
			push_error("STOCK_GRASS_FAIL P3 UI geometry/input")
			get_tree().quit(1)
			return
	get_window().size=old
	print("STOCK_P3_READY")
	get_tree().quit(0)

func _notification(what: int) -> void:
	super._notification(what)
	if p_running and what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		p_interrupted=true

func start() -> void:
	if not running and not native_active:
		p_size_events.clear()
		if is_instance_valid(p_advanced) and p_advanced.visible:
			_p_toggle_advanced()
	super.start()
	if running and is_instance_valid(p_button):
		p_button.disabled=true

func finish() -> void:
	if running:
		shader_guard["view_occlusion"]=get_viewport().use_occlusion_culling
		shader_guard["full_world_physics"]=terrain.collision_mode==3
		var sun := get_node_or_null("Sun") as DirectionalLight3D
		if sun!=null:
			shader_guard["sun_shadows"]=sun.shadow_enabled
			shader_guard["sun_shadow_distance_m"]=sun.directional_shadow_max_distance if sun.shadow_enabled else 0.0
	super.finish()
	if is_instance_valid(p_button):
		p_button.disabled=not k4_verified

func _p6_build() -> void:
	var variants:=PFragment.variants(PStatic.code)
	if variants.is_empty():
		return
	if not is_instance_valid(p6_height_texture):
		var rd:=RenderingServer.get_rendering_device()
		var asset:=terrain.assets.get_texture_asset(0)
		var source:=asset.albedo_texture.get_image() if asset!=null and asset.albedo_texture!=null else null
		if rd!=null and source!=null and source.has_mipmaps() and source.get_format()==Image.FORMAT_RGBA8 and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R8_UNORM,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
			var alpha:=PFragment.extract_alpha_rgba8(source.get_data())
			var height:=Image.create_from_data(source.get_width(),source.get_height(),true,Image.FORMAT_R8,alpha)
			if height!=null and not height.is_empty() and height.get_data()==alpha:
				p6_height_texture=ImageTexture.create_from_image(height)
				if is_instance_valid(p6_height_texture):
					p6_height_bytes=alpha.size()
	for id in variants:
		if id=="p6_height_r8" and not is_instance_valid(p6_height_texture):
			continue
		if not p6_shaders.has(id):
			var shader:=Shader.new()
			shader.code=variants[id]
			p6_shaders[id]=shader

func _p7_build() -> bool:
	if not p7_shaders.is_empty():
		return true
	var shaders:=PCost.variants(ProbeK4Static.code)
	if shaders.size()!=3:
		return false
	for id in shaders:
		var shader:=Shader.new()
		shader.code=shaders[id]
		p7_shaders[id]=shader
	return true

func _p7_settle_pacing() -> Dictionary:
	var last: Dictionary={}
	var same:=0
	for i in 48:
		await RenderingServer.frame_post_draw
		var now:=_p_pacing()
		same=same+1 if last==now else 1
		last=now
		if same>=8:
			return now
	return {}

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
	elif p7_shaders.has(id):
		exact_probe=p7_shaders[id]
	elif p6_shaders.has(id):
		exact_probe=p6_shaders[id]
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
		if id in ["p7_no_tex","p7_both"]:
			terrain.material.set_shader_param("p7_albedo_constant",Vector3(.24,.30,.12))
			terrain.material.set_shader_param("p7_surface_constant",Vector4(.5,.5,.85,.72))
			terrain.material.set_shader_param("p7_height_constant",.6)
		if id=="p6_height_r8":
			terrain.material.set_shader_param("p6_height",p6_height_texture)
	else:
		_bind_grass_arm()

func _p_binding(id: String) -> Dictionary:
	var actual: Variant=terrain.material.get_shader_param("raw_surface" if surface_enabled else "grass_arm")
	var expected: Texture2D=surface_texture if surface_enabled else grass_arm
	var tex_ok: bool=actual is Texture2D and is_instance_valid(expected) and actual.get_rid()==expected.get_rid()
	if id in ["p7_no_tex","p7_both"]:
		tex_ok=terrain.material.get_shader_param("p7_albedo_constant") is Vector3
	if p7_shaders.has(id):
		tex_ok=tex_ok and grass_shader.code==p7_shaders[id].code
	if id=="p6_height_r8":
		var bound: Variant=terrain.material.get_shader_param("p6_height")
		tex_ok=tex_ok and bound is Texture2D and bound.get_rid()==p6_height_texture.get_rid()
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

func _p_pacing() -> Dictionary:
	return PPacing.context(Engine.max_fps, DisplayServer.window_get_vsync_mode(),
		DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen()))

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
	var pacing_start:=_p_pacing()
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
	return {"gpu":_k5_stats(g),"cpu":_k5_stats(c),"frame":_k5_stats(wall),"physics":_k5_stats(physics),"gpu_samples_ms":g,"frame_samples_ms":wall,"draws":diagnostic._avg(draws),"primitives":diagnostic._avg(prim),"gpu_nonzero_read_coverage_complete":g.size()==samples,"pacing":PPacing.classify(pacing_start,_p_pacing(),g.size(),wall.size())}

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
	p_size_events.clear()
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
	var requested_sync:=PCost.requested_vsync(OS.get_name()=="Android",sync)
	if requested_sync!=sync:
		DisplayServer.window_set_vsync_mode(requested_sync)
	vp.scaling_3d_scale=1.0
	var pacing_before:=await _p7_settle_pacing()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var failure: Array[String]=[]
	if pacing_before.is_empty():
		failure.append("presentation settings did not settle")
	if not _p7_build():
		failure.append("P7 shader template did not match K4")
	var candidates: Array[String]=["packed","k4"]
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
	var policy:=PQuality.plan(candidates,accepted,failure.is_empty())
	var timing_poses: Array[int]=[0,5]
	var probe_visuals: Array[Dictionary]=[]
	if policy.measure and bool(accepted["k4"]):
		_o_pose(0)
		_p_apply("k4")
		var ref:=await _p_capture("k4")
		for probe in ["p7_no_tex","p7_unlit","p7_both"]:
			_p_apply(probe)
			var capture:=await _p_capture(probe)
			var difference:=_diff(ref.image,capture.image)
			var ok:=bool(capture.binding.ok) and bool(capture.stable) and int(difference.get("max_delta",0))>1
			var check:={"mode":probe,"ok":ok,"diff":difference,"binding":capture.binding}
			probe_visuals.append(check)
			print("STOCK_P7_PROBE ",JSON.stringify(check))
			if not ok:
				failure.append("diagnostic probe did not render: "+probe)
		if failure.is_empty():
			for pose in timing_poses:
				_o_pose(pose)
				for round_index in range(2):
					var order: Array=PCost.P7_MODES.duplicate()
					if (round_index+int(pose==5))%2==1:
						order.reverse()
					for id: String in order:
						if p_interrupted and not p_ci:
							break
						_p_apply(id)
						await _p_progress_text("P7: "+id+" · konum "+str(pose))
						var row:=await _p_sample(rid)
						row.merge({"mode":id,"pose":pose,"round":round_index,"diagnostic_only":id!="k4","scale":vp.scaling_3d_scale,"viewport":[vp.size.x,vp.size.y],"binding":_p_binding(id),"native":terrain.get_meta("stock_native_stats",{}).duplicate(true)})
						rows.append(row)
						print("STOCK_P_GPU ",JSON.stringify(row))
	else:
		failure.append("K4 baseline invalid; timing blocked")
	if p_interrupted and not p_ci:
		failure.append("focus lost")
	if not p_size_events.is_empty():
		failure.append("viewport resized during benchmark")
	if rows.any(func(row: Dictionary) -> bool: return not PCost.anchor_ok(pacing_before,row.pacing)):
		failure.append("presentation settings changed during sample")
	var pacing_after:=_p_pacing()
	if not pacing_before.is_empty() and pacing_before!=pacing_after:
		failure.append("presentation settings changed during benchmark")
	var wall_only_rows:=rows.filter(func(row: Dictionary) -> bool: return row.pacing.source=="presentation_only").size()
	# Candidate rejection is evidence, not a reason to discard valid diagnostics.
	# Release gate remains independent and strict. No automatic winner.
	var complete: bool=failure.is_empty() and rows.size()==timing_poses.size()*2*PCost.P7_MODES.size() and probe_visuals.size()==3 and rows.all(func(row: Dictionary) -> bool: return bool(row.binding.ok) and float(row.scale)==1.0)
	var result: Dictionary={"schema":"terrain3d-p7-device-v1","probe_visuals":probe_visuals,"quality_policy":policy,"strict_baseline_pass":policy.strict_baseline_pass,"rejected_modes":policy.rejected,"pacing_before":pacing_before,"pacing_after":pacing_after,"vsync_requested_mode":requested_sync,"presentation_only_rows":wall_only_rows,"complete":complete,"failure":failure,"accepted":accepted,"rows":rows,"visuals":visuals,"device":OS.get_model_name(),"gpu_adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"ci_software":p_ci,"viewport":[vp.size.x,vp.size.y],"scale":1.0,"original_scale":scale,"viewport_resize_events":p_size_events,"gpu_capture_freshness_verified":false,"gpu_nonzero_read_coverage_complete":complete and rows.all(func(row: Dictionary) -> bool: return bool(row.get("gpu_nonzero_read_coverage_complete",false))),"mesh_lods":terrain.mesh_lods,"mesh_size":terrain.mesh_size,"far":camera.far,"collision_mode":terrain.collision_mode,"note":"Stored GPU readings may repeat; capture freshness is not verified. Presentation-only rows cannot prove work headroom. Even when engine caps report off, an Android compositor can still limit presentation. All four probe cells render at full resolution. Probe outputs are diagnostic only and cannot be used as production materials. Effects interact and are not additive."}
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
	var file:=FileAccess.open("user://Terrain3D_P7_GPU.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	copy_button.disabled=false
	status.text=("GPU ölçüm: "+str(rows.size())+" · "+str(policy.rejected.size())+" ret · JSON kopyala") if complete else "Derin GPU test eksik · JSON kopyala"
	print("STOCK_P_READY ",JSON.stringify({"complete":complete,"accepted":accepted,"failure":failure,"rows":rows.size(),"visuals":visuals.size(),"presentation_only_rows":wall_only_rows,"strict_baseline_pass":policy.strict_baseline_pass,"vsync_reported_mode":pacing_before.reported_vsync_mode}))
	if p_ci:
		get_tree().quit(0 if complete and bool(policy.strict_baseline_pass) else 1)
