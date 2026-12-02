extends Node3D
const Land=preload("res://archipelago/landscape.gd")
const Water=preload("res://archipelago/water.gd")
const Vegetation=preload("res://archipelago/vegetation.gd")
const DIR:="res://archipelago/data"
const LIB:="res://archipelago/materials"
const MATERIALS:=["vegetation/grass_ground","forest/forrest_ground_03","coast/damp_beach_sand","rock/rock_face","gravel/dry_river_pebbles","soil/dirt"]
const SPAWN:=Vector2(364,395)
var land: Land=Land.new()
var terrain: Terrain3D
var nature: Vegetation
var rendered_frames:=0
var first_draw_usec:=0
var launch_usec:=0
var player: CharacterBody3D
var camera: Camera3D
var animation: AnimationPlayer
var yaw:=0.0
var pitch:=.27
var stick:=Vector2.ZERO
var touch_origin:=Vector2.ZERO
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
	if ci_mode in ["physics","spawn","overview"]:
		RenderingServer.render_loop_enabled=false
		ci_start_usec=Time.get_ticks_usec()
		print("ARCHIPELAGO_CI_PHASE enter mode=",ci_mode)
func _ready() -> void:
	launch_usec=Time.get_ticks_usec()
	Engine.max_fps=60
	var manifest: Variant=JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("manifest.json")))
	if not manifest is Dictionary or manifest.get("regions",0)!=16:
		fail("world manifest")
		return
	terrain=Terrain3D.new()
	terrain.material=Terrain3DMaterial.new()
	terrain.material.world_background=Terrain3DMaterial.NONE
	terrain.material.max_regions=64
	terrain.vertex_spacing=.25
	terrain.mesh_size=48
	terrain.mesh_lods=4
	terrain.collision_mode=1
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
	var shore:=load("res://archipelago/shore.res") as Image
	if shore==null:
		fail("shore data")
		return
	var water:=Water.new()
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
	hud.text="FARE | Dört Ada\nSol: hareket • Sağ: kamera • çift dokun: zıpla"
	canvas.add_child(hud)
	ready_ok=true
	print("ARCHIPELAGO_READY bones=",bones," animation=",animation!=null," regions=",terrain.data.get_region_count())
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)
	if ci_mode in ["physics","spawn","overview"]:
		_smoke.call_deferred()
	elif ci_mode=="play":
		_play_smoke.call_deferred()
func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		move_id=-1
		look_id=-1
		stick=Vector2.ZERO
func _input(e: InputEvent) -> void:
	if not ready_ok:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			if e.double_tap:
				jump=true
			if e.position.x<get_viewport().get_visible_rect().size.x*.50 and move_id<0:
				move_id=e.index
				touch_origin=e.position
			elif look_id<0:
				look_id=e.index
		else:
			if e.index==move_id:
				move_id=-1
				stick=Vector2.ZERO
			if e.index==look_id:
				look_id=-1
	elif e is InputEventScreenDrag:
		if e.index==move_id:
			stick=(e.position-touch_origin).limit_length(72.0)/72.0
		elif e.index==look_id:
			yaw-=e.relative.x*.004
			pitch=clampf(pitch-e.relative.y*.004,-.1,.9)
	elif e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw-=e.relative.x*.004
		pitch=clampf(pitch-e.relative.y*.004,-.1,.9)
	elif e is InputEventKey and e.pressed and e.keycode==KEY_SPACE:
		jump=true
func _physics_process(dt: float) -> void:
	if not ready_ok:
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
	player.velocity.x=move_toward(player.velocity.x,v.x*speed,dt*16)
	player.velocity.z=move_toward(player.velocity.z,v.z*speed,dt*16)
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
	var offset:=Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*3.0
	var goal: Vector3=target+offset
	if dt<1.0:
		var q:=PhysicsRayQueryParameters3D.create(target,goal,1)
		var hit:=get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			goal=target+(hit.position-target)*.88
	camera.global_position=goal if dt>=1.0 else camera.global_position.lerp(goal,minf(1.0,dt*11.0))
	camera.look_at(target,Vector3.UP)
func _process(dt: float) -> void:
	if not ready_ok:
		return
	elapsed+=dt
	if elapsed>=.5:
		elapsed=0.0
		hud.text="FARE | Dört Ada   %d FPS\nSol: hareket • Sağ: kamera • çift dokun: zıpla" % Engine.get_frames_per_second()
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

func _on_frame_drawn() -> void:
	rendered_frames+=1
	if rendered_frames==1:
		first_draw_usec=Time.get_ticks_usec()
		print("ARCHIPELAGO_FIRST_FRAME ms=",(first_draw_usec-launch_usec)/1000," active_nature_triangles=",nature.get_meta("active_triangles_upper_bound",0))
	if rendered_frames==120:
		print("ARCHIPELAGO_CONTINUOUS_RENDER frames=",rendered_frames," fps=",Engine.get_frames_per_second()," draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," static_memory=",Performance.get_monitor(Performance.MEMORY_STATIC))
func _play_smoke() -> void:
	# Full default render loop, normal gameplay settings; no forced draws.
	var origin:=player.global_position
	for i in range(30):
		await RenderingServer.frame_post_draw
	stick=Vector2(0,-.5)
	for i in range(90):
		await RenderingServer.frame_post_draw
	stick=Vector2.ZERO
	var moved:=player.global_position.distance_to(origin)
	if rendered_frames<120 or not is_finite(moved) or moved<.15:
		fail("continuous play motion "+str(moved))
		return
	var img:=get_viewport().get_texture().get_image()
	if img==null or img.is_empty() or img.save_png("user://archipelago_play.png")!=OK:
		fail("continuous play image")
		return
	print("ARCHIPELAGO_PLAY_OK frames=",rendered_frames," moved=",moved," nature_peak=",nature.budget_peak," viewport=",get_viewport().size)
	get_tree().quit(0)
