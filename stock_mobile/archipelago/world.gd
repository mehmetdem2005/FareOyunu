extends Node3D
const Land=preload("res://archipelago/landscape.gd")
const Water=preload("res://archipelago/water.gd")
const Vegetation=preload("res://archipelago/vegetation.gd")
const TouchHUD=preload("res://archipelago/touch_hud.gd")
const MobilePBR=preload("res://archipelago/mobile_multimaterial.gdshader")
const DIR:="res://archipelago/data"
const QUALITY_FILE:="res://archipelago/verified_quality.json"
var verified_native:=0
var verified_fast:=false
var manifest_hash:=""
const LIB:="res://archipelago/materials"
const MATERIALS:=["vegetation/grass_ground","forest/forrest_ground_03","coast/damp_beach_sand","rock/rock_face","gravel/dry_river_pebbles","soil/dirt"]
const SPAWN:=Vector2(364,395)
const WORLD_MESH_SIZE:=32
const WORLD_MESH_LODS:=5
const OLD_MESH_SIZE:=48
const OLD_MESH_LODS:=4
var land: Land=Land.new()
var terrain: Terrain3D
var nature: Vegetation
var rendered_frames:=0
var draw_start:=0
var first_draw_usec:=0
var launch_usec:=0
var player: CharacterBody3D
var camera: Camera3D
var animation: AnimationPlayer
var yaw:=0.0
var pitch:=.27
var stick:=Vector2.ZERO
var touch_hud: TouchHUD
var water: Node3D
var jump_id:=-1
var shadow_proxy: Node3D
var shadow_proxy_button: Button
var shadow_proxy_active:=false
var terrain_shadow_mode:=RenderingServer.SHADOW_CASTING_SETTING_ON
var diagnostics_running:=false
var diagnostics_button: Button
var report_text:=""
var copy_report: Button
var move_id:=-1
var look_id:=-1
var jump:=false
var ready_ok:=false
var hud: Label
var elapsed:=0.0
var ci_mode:=OS.get_environment("ARCHIPELAGO_CI")
var ci_start_usec:=0
var ci_draws:=0
var ci_physics_ticks:=0
func fail(reason: String) -> void:
	push_error("ARCHIPELAGO_FAIL "+reason)
	get_tree().quit(1)
func _enter_tree() -> void:
	# CI only: avoid software rendering on every physics tick. Gameplay is unchanged.
	if ci_mode in ["physics","spawn","overview","quality"]:
		RenderingServer.render_loop_enabled=false
		ci_start_usec=Time.get_ticks_usec()
		print("ARCHIPELAGO_CI_PHASE enter mode=",ci_mode)
func _ready() -> void:
	launch_usec=Time.get_ticks_usec()
	Engine.max_fps=60
	var manifest: Variant=JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("manifest.json")))
	if not manifest is Dictionary or manifest.get("regions",0)!=16 or manifest.get("paint_block_samples",0)!=4 or not manifest.get("no_holes",false):
		fail("world manifest")
		return
	var hashes: Dictionary=manifest.get("files",{})
	if hashes.size()!=16:
		fail("immutable region hashes")
		return
	for file: String in hashes:
		if FileAccess.get_sha256(DIR.path_join(file))!=str(hashes[file]):
			fail("region integrity "+file)
			return
	var ranges:=PackedFloat32Array(manifest.get("tight_ranges",[]))
	if ranges.size()!=2048:
		fail("tight ranges size")
		return
	for i in range(1024):
		if not is_finite(ranges[i*2]) or not is_finite(ranges[i*2+1]) or ranges[i*2]>ranges[i*2+1]:
			fail("tight ranges values")
			return
	manifest_hash=FileAccess.get_sha256(DIR.path_join("manifest.json"))
	_read_quality_marker()
	terrain=Terrain3D.new()
	terrain.material=Terrain3DMaterial.new()
	terrain.material.world_background=Terrain3DMaterial.NONE
	terrain.material.max_regions=64
	terrain.vertex_spacing=.25
	terrain.mesh_size=WORLD_MESH_SIZE
	terrain.mesh_lods=WORLD_MESH_LODS
	terrain.collision_mode=1
	# Finite immutable baked regions, exact native transform reuse and conservative region culling.
	terrain.set_meta("stock_native_mode",verified_native if OS.get_environment("ARCHIPELAGO_NATIVE_BASELINE")!="1" else 0)
	terrain.set_meta("stock_static_bounds_verified",true)
	terrain.set_meta("mobile_tight_height_ranges",ranges)
	terrain.set_meta("mobile_tile_strips",true)
	terrain.data_directory=DIR
	terrain.free_editor_textures=false
	terrain.assets=Terrain3DAssets.new()
	for i in range(MATERIALS.size()):
		var p: String=LIB.path_join(MATERIALS[i])
		var a:=load(p.path_join("albedo_height_mips.res")) as Image
		var n:=load(p.path_join("normal_roughness_mips.res")) as Image
		if a==null or n==null or a.get_size()!=Vector2i(1024,1024) or n.get_mipmap_count()!=10:
			fail("material "+p)
			return
		var asset:=Terrain3DTextureAsset.new()
		asset.name=MATERIALS[i].get_file()
		asset.albedo_texture=ImageTexture.create_from_image(a)
		asset.normal_texture=ImageTexture.create_from_image(n)
		asset.uv_scale=.50
		terrain.assets.set_texture_asset(i,asset)
	add_child(terrain)
	# Retain generic multilayer material. Single-grass P1 shader is invalid here.
	terrain.material.shader_override_enabled=false
	if OS.get_environment("ARCHIPELAGO_STOCK_SHADER")!="1":
		terrain.material.shader_override=MobilePBR
		terrain.material.shader_override_enabled=true
		terrain.material.set_shader_param("arch_fast",verified_fast)
		print("ARCHIPELAGO_PBR_ACTIVE ",MobilePBR.code.sha256_text()," materials=",terrain.assets.get_texture_count())
	var pick:=terrain.get_node_or_null("MouseViewport") as SubViewport
	if pick!=null:
		pick.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if terrain.data.get_region_count()!=16 or terrain.assets.get_texture_count()!=6:
		fail("runtime terrain/material count")
		return
	player=CharacterBody3D.new()
	player.name="MousePlayer"
	player.collision_layer=2
	player.collision_mask=1
	player.floor_snap_length=.16
	player.position=Vector3(SPAWN.x,land.height(SPAWN.x,SPAWN.y)+.6,SPAWN.y)
	var shape:=CollisionShape3D.new()
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.24
	capsule.height=.84
	shape.shape=capsule
	player.add_child(shape)
	add_child(player)
	var holder:=Node3D.new()
	holder.position.y=-.41
	holder.rotation.y=PI
	player.add_child(holder)
	var model:=load("res://archipelago/models/mouse_r39_corrected.glb") as PackedScene
	if model==null:
		fail("original mouse missing")
		return
	var actor:=model.instantiate() as Node3D
	holder.add_child(actor)
	var bones:=0
	for s: Node in actor.find_children("*","Skeleton3D",true,false):
		bones=maxi(bones,(s as Skeleton3D).get_bone_count())
	for a: Node in actor.find_children("*","AnimationPlayer",true,false):
		if (a as AnimationPlayer).has_animation("MouseRig"):
			animation=a as AnimationPlayer
			animation.get_animation("MouseRig").loop_mode=Animation.LOOP_LINEAR
			break
	if bones<49 or animation==null:
		fail("original rig lost "+str(bones))
		return
	camera=Camera3D.new()
	camera.current=true
	camera.near=.055
	camera.far=160.0
	camera.fov=65
	add_child(camera)
	_follow(1.0)
	terrain.set_camera(camera)
	terrain_shadow_mode=terrain.cast_shadows
	var shore:=load("res://archipelago/shore.res") as Image
	if shore==null:
		fail("shore data")
		return
	water=Water.new()
	add_child(water)
	water.build(land,ImageTexture.create_from_image(shore))
	nature=Vegetation.new()
	add_child(nature)
	if not nature.build(land):
		fail("nature assets")
		return
	nature.update_lods(camera.global_position)
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	hud=Label.new()
	hud.position=Vector2(14,10)
	hud.text="FARE | Dört Ada\nSol: hareket • Sağ: kamera • ↑ zıpla"
	canvas.add_child(hud)
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	touch_hud=TouchHUD.new()
	canvas.add_child(touch_hud)
	get_viewport().size_changed.connect(_reset_touch)
	diagnostics_button=Button.new()
	diagnostics_button.text="FPS teşhis"
	canvas.add_child(diagnostics_button)
	diagnostics_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	diagnostics_button.offset_left=-150
	diagnostics_button.offset_right=-12
	diagnostics_button.offset_top=12
	diagnostics_button.offset_bottom=54
	diagnostics_button.pressed.connect(_diagnose)
	copy_report=Button.new()
	copy_report.text="JSON kopyala"
	canvas.add_child(copy_report)
	copy_report.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	copy_report.offset_left=-150
	copy_report.offset_right=-12
	copy_report.offset_top=62
	copy_report.offset_bottom=104
	copy_report.hide()
	copy_report.pressed.connect(func(): DisplayServer.clipboard_set(report_text))
	shadow_proxy_button=Button.new()
	shadow_proxy_button.text="V7 gölge: kapalı"
	canvas.add_child(shadow_proxy_button)
	shadow_proxy_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	shadow_proxy_button.offset_left=-174
	shadow_proxy_button.offset_right=-12
	shadow_proxy_button.offset_top=110
	shadow_proxy_button.offset_bottom=152
	shadow_proxy_button.pressed.connect(_toggle_shadow_proxy)
	ready_ok=true
	print("ARCHIPELAGO_READY bones=",bones," animation=",animation!=null," regions=",terrain.data.get_region_count())
	draw_start=Engine.get_frames_drawn()
	if ci_mode in ["physics","spawn","overview"]:
		_smoke.call_deferred()
	elif ci_mode=="play":
		_play_smoke.call_deferred()
	elif ci_mode=="diagnostics":
		_diagnose.call_deferred()
	elif ci_mode=="quality":
		_quality_smoke.call_deferred()
	elif ci_mode=="stock_quality":
		_stock_quality_smoke.call_deferred()
func _reset_touch() -> void:
	move_id=-1
	look_id=-1
	jump_id=-1
	stick=Vector2.ZERO
	jump=false
	if is_instance_valid(touch_hud):
		touch_hud.reset()
func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_PAUSED:
		_reset_touch()
func _look(delta: Vector2) -> void:
	var sensitivity:=2.25/maxf(240.0,get_viewport().get_visible_rect().size.y)
	yaw=wrapf(yaw-delta.x*sensitivity,-PI,PI)
	pitch=clampf(pitch+delta.y*sensitivity,-.15,1.1)
func _input(e: InputEvent) -> void:
	if not ready_ok or diagnostics_running:
		return
	if e is InputEventScreenTouch:
		if e.pressed and not e.canceled:
			if e.index in [move_id,look_id,jump_id]:
				return
			if diagnostics_button.get_global_rect().has_point(e.position) or (copy_report.visible and copy_report.get_global_rect().has_point(e.position)) or shadow_proxy_button.get_global_rect().has_point(e.position):
				return
			if jump_id<0 and touch_hud.jump_hit(e.position):
				jump_id=e.index
				jump=true
			elif move_id<0 and e.position.x<get_viewport().get_visible_rect().size.x*.5:
				move_id=e.index
				touch_hud.begin(e.position)
			elif look_id<0 and e.position.x>=get_viewport().get_visible_rect().size.x*.5:
				look_id=e.index
			else:
				return
			if ci_mode!="play":
				get_viewport().set_input_as_handled()
		else:
			var owned: bool=e.index in [move_id,look_id,jump_id]
			if e.index==move_id:
				move_id=-1
				stick=Vector2.ZERO
				touch_hud.reset()
			if e.index==look_id:
				look_id=-1
			if e.index==jump_id:
				jump_id=-1
			if owned and ci_mode!="play":
				get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		if e.index==move_id:
			stick=touch_hud.update_axis(e.position)
			if ci_mode!="play":
				get_viewport().set_input_as_handled()
		elif e.index==look_id:
			_look(e.relative)
			if ci_mode!="play":
				get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_look(e.relative)
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode==KEY_SPACE:
		jump=true
func _physics_process(dt: float) -> void:
	if not ready_ok or diagnostics_running:
		return
	if ci_mode in ["physics","spawn","overview"]:
		ci_physics_ticks+=1
	var axis:=stick
	var keys:=Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
	if keys.length_squared()>0.0:
		axis=keys.limit_length()
	var v: Vector3=Basis(Vector3.UP,yaw)*Vector3(axis.x,0,axis.y)
	var p:=player.global_position
	var floor_h: float=terrain.data.get_height(p)
	var water_y: float=land.water_level(p.x,p.z)
	var swimming:=is_finite(floor_h) and floor_h<water_y-.2 and p.y<water_y+.25
	var speed:=1.8 if swimming else (5.5 if Input.is_key_pressed(KEY_SHIFT) else 3.2)
	player.velocity.x=move_toward(player.velocity.x,v.x*speed,dt*32)
	player.velocity.z=move_toward(player.velocity.z,v.z*speed,dt*32)
	if swimming:
		player.velocity.y=clampf((water_y+.17-p.y)*5.0,-1.4,1.4)
	elif player.is_on_floor():
		player.velocity.y=3.1 if jump else -.1
	else:
		player.velocity.y-=12.0*dt
	jump=false
	if v.length_squared()>.02:
		player.rotation.y=lerp_angle(player.rotation.y,atan2(-v.x,-v.z),minf(dt*12.0,1.0))
	player.move_and_slide()
	if p.y< -20.0 or p.x<1.0 or p.z<1.0 or p.x>511.0 or p.z>511.0:
		player.global_position=Vector3(SPAWN.x,land.height(SPAWN.x,SPAWN.y)+.65,SPAWN.y)
		player.velocity=Vector3.ZERO
	_follow(dt)
	if animation!=null:
		if v.length_squared()>.02:
			if not animation.is_playing():
				animation.play("MouseRig")
			animation.speed_scale=speed/3.2
		elif animation.is_playing():
			animation.pause()
func _follow(dt: float) -> void:
	var target:=player.global_position+Vector3(0,.25,0)
	var offset: Vector3=Basis(Vector3.UP,yaw)*Vector3(0,sin(pitch),cos(pitch))*3.0
	var goal: Vector3=target+offset
	if dt<1.0:
		var q:=PhysicsRayQueryParameters3D.create(target,goal,1)
		var hit:=get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			goal=target+(hit.position-target)*.88
	camera.global_position=goal if dt>=1.0 else camera.global_position.lerp(goal,minf(1.0,dt*11.0))
	camera.look_at(target,Vector3.UP)
func _process(dt: float) -> void:
	if RenderingServer.render_loop_enabled:
		_poll_draw_count()
	if not ready_ok:
		return
	elapsed+=dt
	if elapsed>=.5:
		elapsed=0.0
		hud.text="FARE | Dört Ada   %d FPS\nSol: hareket • Sağ: kamera • ↑ zıpla" % Engine.get_frames_per_second()
func _phase(name: String) -> void:
	print("ARCHIPELAGO_CI_PHASE ",name," elapsed_ms=",(Time.get_ticks_usec()-ci_start_usec)/1000," physics_ticks=",ci_physics_ticks," draws=",ci_draws)
func _capture(path: String) -> bool:
	# Explicit draws with a synchronous readback. No wait for a signal from a disabled loop.
	for i in range(2):
		_phase("draw_begin_"+str(i))
		RenderingServer.force_draw(true,1.0/60.0)
		RenderingServer.force_sync()
		ci_draws+=1
		_phase("draw_end_"+str(i))
	var img:=get_viewport().get_texture().get_image()
	if img==null or img.is_empty():
		return false
	var colors: Dictionary={}
	for y in range(0,img.get_height(),8):
		for x in range(0,img.get_width(),8):
			colors[img.get_pixel(x,y).to_html(false)]=true
	if colors.size()<24:
		push_error("ARCHIPELAGO_FAIL blank render unique_colors="+str(colors.size()))
		return false
	_phase("capture colors="+str(colors.size())+" size="+str(img.get_size()))
	return img.save_png(path)==OK
func _smoke() -> void:
	_phase("physics_begin")
	for i in range(90):
		await get_tree().physics_frame
		if i in [0,29,59,89]:
			_phase("physics_"+str(i+1))
	ready_ok=false
	var p:=player.global_position
	var q:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*3,p-Vector3.UP*4,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	var expected: float=terrain.data.get_height(p)
	if hit.is_empty() or not is_finite(p.y) or not is_finite(expected):
		fail("spawn physics")
		return
	if absf(float(hit.position.y)-expected)>.25 or absf(p.y-expected)>1.2 or not player.is_on_floor():
		fail("spawn floor mismatch "+str([p,hit.position,expected,player.is_on_floor()]))
		return
	_phase("physics_pass")
	if ci_mode=="physics":
		print("ARCHIPELAGO_PHYSICS_OK collision=",hit.position," expected=",expected," ticks=",ci_physics_ticks)
		get_tree().quit(0)
		return
	if ci_mode=="overview":
		camera.global_position=Vector3(256,430,545)
		camera.far=1000.0
		camera.look_at(Vector3(256,0,256),Vector3.UP)
		terrain.mesh_lods=7
		# Overview uses only distant LODs.
		nature.overview_mode=true
		nature.update_lods(camera.global_position,true)
		# Let native clipmap update camera/LOD before explicit draw.
		for i in range(4):
			await get_tree().process_frame
		_phase("overview_camera_ready")
	var out: String="user://archipelago_"+ci_mode+".png"
	if not _capture(out):
		fail("render capture "+ci_mode)
		return
	print("ARCHIPELAGO_VISUAL_OK mode=",ci_mode," renderer=",RenderingServer.get_current_rendering_method()," draws=",ci_draws)
	get_tree().quit(0)

# Signal handler is deferred; all coroutines run from SceneTree.process_frame.
func _next_draw() -> void:
	var before:=Engine.get_frames_drawn()
	while Engine.get_frames_drawn()<=before:
		await get_tree().process_frame
	_poll_draw_count()
func _poll_draw_count() -> void:
	# Main SceneTree only: no render-thread signal subscriptions.
	var count:=maxi(0,Engine.get_frames_drawn()-draw_start)
	var previous:=rendered_frames
	rendered_frames=count
	if previous==0 and count>0:
		first_draw_usec=Time.get_ticks_usec()
		print("ARCHIPELAGO_FIRST_FRAME ms=",(first_draw_usec-launch_usec)/1000," active_nature_triangles=",nature.get_meta("active_triangles_upper_bound",0))
	if previous<120 and count>=120:
		print("ARCHIPELAGO_CONTINUOUS_RENDER frames=",count," fps=",Engine.get_frames_per_second()," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," static_memory=",Performance.get_monitor(Performance.MEMORY_STATIC))
func _play_smoke() -> void:
	# Full default render loop, normal gameplay settings; no forced draws.
	var origin:=player.global_position
	var start_draw:=Engine.get_frames_drawn()
	for i in range(30):
		await _next_draw()
	await get_tree().process_frame
	if not _test_touch():
		fail("touch ownership")
		return
	stick=Vector2(0,-.5)
	for i in range(90):
		await _next_draw()
	await get_tree().process_frame
	stick=Vector2.ZERO
	var moved:=player.global_position.distance_to(origin)
	if Engine.get_frames_drawn()-start_draw<120 or not is_finite(moved) or moved<.15:
		fail("continuous play motion "+str(moved))
		return
	RenderingServer.force_sync()
	var img:=get_viewport().get_texture().get_image()
	if img==null or img.is_empty() or img.save_png("user://archipelago_play.png")!=OK:
		fail("continuous play image")
		return
	print("ARCHIPELAGO_PLAY_OK frames=",rendered_frames," moved=",moved," nature_peak=",nature.budget_peak," viewport=",get_viewport().size)
	get_tree().quit(0)

func _test_touch() -> bool:
	var start:=touch_hud.home()
	var right:=Vector2(get_viewport().size.x*.75,get_viewport().size.y*.40)
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var a:=InputEventScreenTouch.new()
	a.index=11
	a.pressed=true
	a.position=start
	_input(a)
	var d:=InputEventScreenDrag.new()
	d.index=11
	d.position=start-Vector2(0,touch_hud.radius)
	_input(d)
	var ok:=move_id==11 and stick.y<-.95
	var b:=InputEventScreenTouch.new()
	b.index=12
	b.pressed=true
	b.position=right
	_input(b)
	var look:=InputEventScreenDrag.new()
	look.index=12
	look.relative=Vector2(30,0)
	look.position=right+look.relative
	_input(look)
	ok=ok and look_id==12 and not is_equal_approx(yaw,saved_yaw) and stick.y<-.95
	var j:=InputEventScreenTouch.new()
	j.index=13
	j.pressed=true
	j.position=touch_hud.jump_center()
	_input(j)
	ok=ok and jump and jump_id==13 and move_id==11 and look_id==12
	b.pressed=false
	_input(b)
	ok=ok and look_id==-1 and move_id==11
	a.pressed=false
	_input(a)
	ok=ok and stick==Vector2.ZERO and move_id==-1
	_reset_touch()
	ok=ok and jump_id==-1 and not jump
	yaw=saved_yaw
	pitch=saved_pitch
	print("ARCHIPELAGO_TOUCH_OK ",ok)
	return ok
func _diag_row(label: String) -> Dictionary:
	for i in range(5 if ci_mode=="diagnostics" else 12):
		await _next_draw()
	var frames: Array[float]=[]
	var gpu: Array[float]=[]
	var cpu: Array[float]=[]
	var rid:=get_viewport().get_viewport_rid()
	var last:=Time.get_ticks_usec()
	var draws:=0.0
	var primitives:=0.0
	var shadow_primitives:=0.0
	var visible_primitives:=0.0
	var samples:=12 if ci_mode=="diagnostics" else 45
	var main_cpu: Array[float]=[]
	var physics_cpu: Array[float]=[]
	for i in range(samples):
		await _next_draw()
		var now:=Time.get_ticks_usec()
		frames.append(float(now-last)/1000.0)
		last=now
		var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
		if is_finite(g) and g>0.0:
			gpu.append(g)
		if is_finite(c) and c>0.0:
			cpu.append(c)
		draws+=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		primitives+=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		shadow_primitives+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		visible_primitives+=RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
		main_cpu.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		physics_cpu.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
	await get_tree().process_frame
	return {"mode":label,"frame_ms":_diag_stats(frames),"gpu_ms":_diag_stats(gpu),"cpu_render_ms":_diag_stats(cpu),"draws":draws/samples,"primitives":primitives/samples,"shadow_primitives":shadow_primitives/samples,"visible_primitives":visible_primitives/samples,"main_cpu_ms":_diag_stats(main_cpu),"physics_cpu_ms":_diag_stats(physics_cpu),"native":terrain.get_meta("stock_native_stats",{}).duplicate(true),"viewport":[get_viewport().size.x,get_viewport().size.y],"scale":get_viewport().scaling_3d_scale}
func _diag_stats(values: Array[float]) -> Dictionary:
	if values.is_empty():
		return {"n":0}
	values.sort()
	var sum:=0.0
	for value in values:
		sum+=value
	return {"n":values.size(),"mean":sum/values.size(),"p50":values[floori(values.size()/2.0)],"p95":values[mini(values.size()-1,ceili(values.size()*.95)-1)],"max":values[-1]}
func _set_world_geometry(size_value: int,lods: int) -> void:
	if terrain.mesh_size!=size_value:
		terrain.mesh_size=size_value
	if terrain.mesh_lods!=lods:
		terrain.mesh_lods=lods
func _set_shadow_proxy(enabled: bool) -> bool:
	if enabled and not is_instance_valid(shadow_proxy):
		var res:=load("res://archipelago/shadow_proxy.res") as PackedScene if ResourceLoader.exists("res://archipelago/shadow_proxy.res") else null
		if res==null:
			return false
		var candidate:=res.instantiate() as Node3D
		if candidate==null:
			return false
		var valid:=candidate.get_child_count()==64
		for n in candidate.get_children():
			valid=valid and n is MeshInstance3D and n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		if not valid:
			candidate.free()
			return false
		candidate.visible=false
		add_child(candidate)
		shadow_proxy=candidate
	terrain.cast_shadows=RenderingServer.SHADOW_CASTING_SETTING_OFF if enabled else terrain_shadow_mode
	if is_instance_valid(shadow_proxy):
		shadow_proxy.visible=enabled and terrain.visible
	shadow_proxy_active=enabled
	return true

func _toggle_shadow_proxy() -> void:
	if diagnostics_running:
		return
	var ok:=_set_shadow_proxy(not shadow_proxy_active)
	shadow_proxy_button.text=("V7 gölge: açık" if shadow_proxy_active else "V7 gölge: kapalı") if ok else "V7 gölge: dosya yok"
	if not ok:
		shadow_proxy_button.disabled=true

func _diagnose() -> void:
	await get_tree().process_frame
	if diagnostics_running:
		return
	diagnostics_running=true
	_reset_touch()
	diagnostics_button.disabled=true
	var proxy_button_disabled:=shadow_proxy_button.disabled
	shadow_proxy_button.disabled=true
	var proxy_start:=shadow_proxy_active
	copy_report.hide()
	var vp:=get_viewport()
	var scale:=vp.scaling_3d_scale
	var cap:=Engine.max_fps
	var sun: DirectionalLight3D=$Sun
	var shadow:=sun.shadow_enabled
	var shadow_mode:=sun.directional_shadow_mode
	var shadow_distance:=sun.directional_shadow_max_distance
	var shadow_fade:=sun.directional_shadow_fade_start
	var mesh_size: int=terrain.mesh_size
	var mesh_lods: int=terrain.mesh_lods
	var water_visible:=water.visible
	var nature_visible:=nature.visible
	var terrain_visible:=terrain.visible
	var native_mode: int=int(terrain.get_meta("stock_native_mode",0))
	var mouse_holder: Node3D=player.get_node_or_null("Node3D") as Node3D
	# Use the actual visual holder, independent of generated names.
	for child in player.get_children():
		if child is Node3D and not child is CollisionShape3D:
			mouse_holder=child as Node3D
			break
	var mouse_visible:=true if mouse_holder==null else mouse_holder.visible
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(),true)
	var rows: Array[Dictionary]=[]
	var modes: Array[String]=["baseline","shadow_proxy","baseline_return"]
	var stock_run:=OS.get_environment("ARCHIPELAGO_STOCK_SHADER")=="1"
	if stock_run:
		modes=["baseline"]
	var captures: Dictionary={}
	var proxy_ok:=true
	for mode in modes:
		water.visible=water_visible and mode!="no_water"
		nature.visible=nature_visible and mode!="no_nature"
		terrain.visible=terrain_visible and mode!="no_terrain"
		sun.shadow_enabled=shadow and mode!="no_shadow"
		var old_shadow:=mode in ["v5_full","v5_shadows"]
		var old_geometry:=mode in ["v5_full","v5_geometry"]
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if old_shadow else shadow_mode
		sun.directional_shadow_max_distance=45.0 if old_shadow else shadow_distance
		sun.directional_shadow_fade_start=.8 if old_shadow else shadow_fade
		_set_world_geometry(OLD_MESH_SIZE if old_geometry else mesh_size,OLD_MESH_LODS if old_geometry else mesh_lods)
		if mouse_holder!=null:
			mouse_holder.visible=mouse_visible and mode!="no_mouse"
		terrain.set_meta("stock_native_mode",0 if mode=="native_off" else native_mode)
		if not stock_run:
			terrain.material.set_shader_param("arch_fast",verified_fast and mode!="shader_reference")
		vp.scaling_3d_scale=scale*.75 if mode=="scale_075" else scale
		diagnostics_button.text=mode
		var applied:=_set_shadow_proxy(mode=="shadow_proxy")
		proxy_ok=proxy_ok and applied
		if not applied:
			continue
		var row:=await _diag_row(mode)
		row["terrain_cast_shadows"]=int(terrain.cast_shadows)
		row["shadow_proxy"]=shadow_proxy_active
		if ci_mode=="diagnostics" and not stock_run:
			var directory:="res://archipelago_runtime_evidence"
			DirAccess.make_dir_recursive_absolute(directory)
			var overlay:=hud.get_parent() as CanvasLayer
			overlay.hide()
			await _next_draw()
			captures[mode]=_capture(directory.path_join(mode+".png"))
			overlay.show()
		row["mesh_size"]=terrain.mesh_size
		row["mesh_lods"]=terrain.mesh_lods
		row["shadow_mode"]=int(sun.directional_shadow_mode)
		row["shadow_distance"]=sun.directional_shadow_max_distance
		row["shadow_enabled"]=sun.shadow_enabled
		row["camera_pos"]=[camera.global_position.x,camera.global_position.y,camera.global_position.z]
		rows.append(row)
		print("ARCHIPELAGO_DIAG_ROW ",JSON.stringify(row))
	water.visible=water_visible
	nature.visible=nature_visible
	terrain.visible=terrain_visible
	_set_shadow_proxy(proxy_start)
	sun.shadow_enabled=shadow
	sun.directional_shadow_mode=shadow_mode
	sun.directional_shadow_max_distance=shadow_distance
	sun.directional_shadow_fade_start=shadow_fade
	_set_world_geometry(mesh_size,mesh_lods)
	if mouse_holder!=null:
		mouse_holder.visible=mouse_visible
	terrain.set_meta("stock_native_mode",native_mode)
	if not stock_run:
		terrain.material.set_shader_param("arch_fast",verified_fast)
	vp.scaling_3d_scale=scale
	Engine.max_fps=cap
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(),false)
	report_text=JSON.stringify({"stock_shader":stock_run,"schema":"archipelago-mobile-v7-shadow-proxy","complete":proxy_ok and rows.size()==modes.size(),"captures":captures,"verified_native":verified_native,"verified_fast":verified_fast,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"vsync":DisplayServer.window_get_vsync_mode(),"rows":rows,"note":"diagnostics only; settings restored; viewport GPU not isolated subsystem; coarse shadow silhouettes may differ; order V6/V7/V6, base mesh and PBR unchanged"})
	var f:=FileAccess.open("user://Archipelago_FPS_stock.json" if stock_run else "user://Archipelago_FPS.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(report_text)
		f.close()
	print("ARCHIPELAGO_DIAG ",report_text)
	copy_report.show()
	diagnostics_button.text="FPS teşhis"
	diagnostics_button.disabled=false
	shadow_proxy_button.disabled=proxy_button_disabled
	diagnostics_running=false
	if ci_mode=="diagnostics":
		if not stock_run and (not proxy_ok or rows.size()!=3 or captures.values().has(false)):
			fail("V7 proxy controls or captures")
			return
		print("ARCHIPELAGO_DIAG_OK rows=",rows.size())
		get_tree().quit(0)

func _read_quality_marker() -> void:
	# CI quality is required before activating a candidate in the shipped world.
	if not FileAccess.file_exists(QUALITY_FILE):
		return
	var marker: Variant=JSON.parse_string(FileAccess.get_file_as_string(QUALITY_FILE))
	if not marker is Dictionary:
		return
	if marker.get("manifest_hash","")!=manifest_hash or marker.get("shader_hash","")!=MobilePBR.code.sha256_text():
		return
	var selected: Dictionary=marker.get("selected",{})
	var accepted: Dictionary=marker.get("accepted",{})
	var id: String=str(selected.get("id",""))
	if not bool(accepted.get(id,false)):
		return
	var modes: Dictionary={"native1":1,"native3":3,"native7":7,"shader":0,"combined1":1,"combined3":3,"combined7":7}
	if not modes.has(id):
		return
	verified_native=int(modes[id])
	verified_fast=id=="shader" or id.begins_with("combined")
	print("ARCHIPELAGO_VERIFIED_CONFIG ",JSON.stringify({"id":id,"native":verified_native,"fast":verified_fast}))
func _quality_image() -> Image:
	# Fixed camera, main-thread only, synchronous readback after warmup.
	for i in range(3):
		await get_tree().process_frame
		RenderingServer.force_draw(true,1.0/60.0)
		RenderingServer.force_sync()
	var img:=get_viewport().get_texture().get_image()
	if img!=null:
		img.convert(Image.FORMAT_RGB8)
	return img
func _quality_diff(a: Image,b: Image) -> Dictionary:
	if a==null or b==null or a.is_empty() or b.is_empty() or a.get_size()!=b.get_size():
		return {"max_delta":999,"mean_delta":999.0,"changed":-1}
	var x:=a.get_data()
	var y:=b.get_data()
	var max_delta:=0
	var sum:=0
	var changed:=0
	for k in range(x.size()):
		var delta:=absi(int(x[k])-int(y[k]))
		max_delta=maxi(max_delta,delta)
		sum+=delta
		changed+=int(delta>0)
	return {"max_delta":max_delta,"changed":changed,"mean_delta":float(sum)/x.size()}
func _quality_config(mode: int,fast: bool) -> void:
	terrain.set_meta("stock_native_mode",mode)
	terrain.material.set_shader_param("arch_fast",fast)
	# Use the same rebuild path as the older visibility experiments, for every case.
	var lods:=terrain.mesh_lods
	terrain.mesh_lods=lods+1
	terrain.mesh_lods=lods
func _quality_smoke() -> void:
	ready_ok=false
	water.hide()
	touch_hud.hide()
	hud.hide()
	diagnostics_button.hide()
	nature.overview_mode=true
	nature.hide()
	player.hide()
	var poses: Array[Vector2]=[SPAWN,Vector2(127.75,128.0),Vector2(374,370),Vector2(478,358)]
	var candidates: Array[Dictionary]=[
		{"id":"native1","mode":1,"fast":false},
		{"id":"native3","mode":3,"fast":false},
		{"id":"native7","mode":7,"fast":false},
		{"id":"shader","mode":0,"fast":true},
		{"id":"combined1","mode":1,"fast":true},
		{"id":"combined3","mode":3,"fast":true},
		{"id":"combined7","mode":7,"fast":true},
	]
	var accepted: Dictionary={}
	var checked: Dictionary={}
	for c: Dictionary in candidates:
		accepted[c.id]=true
		checked[c.id]=0
	for i in range(poses.size()):
		var p: Vector2=poses[i]
		var h: float=terrain.data.get_height(Vector3(p.x,0,p.y))
		camera.global_position=Vector3(p.x,h+5.0,p.y+5.0)
		camera.look_at(Vector3(p.x,h,p.y-6.0),Vector3.UP)
		_quality_config(0,false)
		var before: Image=await _quality_image()
		var repeat: Image=await _quality_image()
		var stable:=_quality_diff(before,repeat)
		if int(stable.max_delta)>1:
			print("ARCHIPELAGO_REFERENCE_UNSTABLE ",JSON.stringify(stable))
			fail("reference unstable pose "+str(i))
			return
		before.save_png("user://quality_"+str(i)+"_reference.png")
		for c: Dictionary in candidates:
			_quality_config(int(c.mode),bool(c.fast))
			var after: Image=await _quality_image()
			var diff:=_quality_diff(before,after)
			var stats: Dictionary=terrain.get_meta("stock_native_stats",{}).duplicate(true)
			var active:=int(stats.get("mode",-1))==int(c.mode)
			var bound: Variant=terrain.material.get_shader_param("arch_fast")
			var binding_ok:=bound is bool and bool(bound)==bool(c.fast)
			_quality_config(0,false)
			var returned: Image=await _quality_image()
			var drift:=_quality_diff(before,returned)
			diff["pose"]=i
			diff["id"]=c.id
			diff["native"]=stats
			diff["binding_ok"]=binding_ok
			diff["reference_return"]=drift
			var ok:=int(diff.max_delta)<=1 and int(drift.max_delta)<=1 and active and binding_ok
			diff["ok"]=ok
			accepted[c.id]=bool(accepted[c.id]) and ok
			checked[c.id]=int(checked[c.id])+1
			print("ARCHIPELAGO_QUALITY_CASE ",JSON.stringify(diff))
			if after!=null:
				after.save_png("user://quality_"+str(i)+"_"+str(c.id)+".png")
			if int(drift.max_delta)>1:
				fail("reference return unstable "+str(c.id)+" pose "+str(i))
				return
	var selected: Dictionary={}
	# Feature priority only; this does not assert fastest phone performance.
	for id: String in ["combined7","combined3","combined1","shader","native7","native3","native1"]:
		if bool(accepted[id]) and int(checked[id])==poses.size():
			selected={"id":id}
			break
	print("ARCHIPELAGO_QUALITY_DECISION ",JSON.stringify({"accepted":accepted,"checked":checked,"selected":selected}))
	if selected.is_empty():
		fail("no quality-equivalent candidate")
		return
	var marker:=FileAccess.open(QUALITY_FILE,FileAccess.WRITE)
	if marker==null:
		fail("quality marker write")
		return
	marker.store_string(JSON.stringify({"schema":1,"manifest_hash":manifest_hash,"shader_hash":MobilePBR.code.sha256_text(),"accepted":accepted,"checked":checked,"selected":selected,"max_allowed_delta":1}))
	marker.close()
	print("ARCHIPELAGO_QUALITY_OK poses=",poses.size()," candidates=",candidates.size()," selected=",selected.id)
	get_tree().quit.call_deferred(0)

func _stock_quality_smoke() -> void:
	# Separate process; never mutate the active shader resource mid-capture.
	ready_ok=false
	water.hide()
	touch_hud.hide()
	hud.hide()
	diagnostics_button.hide()
	nature.overview_mode=true
	nature.hide()
	player.hide()
	var poses: Array[Vector2]=[SPAWN,Vector2(127.75,128.0),Vector2(374,370),Vector2(478,358)]
	for i in range(poses.size()):
		var p: Vector2=poses[i]
		var h: float=terrain.data.get_height(Vector3(p.x,0,p.y))
		camera.global_position=Vector3(p.x,h+5.0,p.y+5.0)
		camera.look_at(Vector3(p.x,h,p.y-6.0),Vector3.UP)
		# Stock renderer runs normal frames instead of force_draw / disabled loop.
		print("ARCHIPELAGO_STOCK_CAPTURE_BEGIN pose=",i)
		for frame in range(5):
			await _next_draw()
		RenderingServer.force_sync()
		var img:=get_viewport().get_texture().get_image()
		if img==null or img.is_empty() or img.save_png("user://quality_"+str(i)+"_stock.png")!=OK:
			fail("stock quality capture "+str(i))
			return
		print("ARCHIPELAGO_STOCK_CAPTURE_OK pose=",i)
	print("ARCHIPELAGO_STOCK_QUALITY_OK poses=",poses.size())
	get_tree().quit.call_deferred(0)
