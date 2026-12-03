extends Node3D
const DIR:="res://valley_data"
const BoundsGuard=preload("res://walk_shader_bounds.gd")
const Stick=preload("res://walk_touch.gd")
const Diagnostic=preload("res://stock_fixed_ab.gd")
const MobileProfile=preload("res://addons/terrain_3d/src/mobile_shader_profile.gd")
const TEST_SECONDS:=45.0
const WARMUP:=3.0
var terrain: Terrain3D
var camera: Camera3D
var hud: Label
var status: Label
var start_button: Button
var stop_button: Button
var copy_button: Button
var frames: Array[float]=[]
var seconds: Array[Dictionary]=[]
var running:=false
var elapsed:=0.0
var second_elapsed:=0.0
var second_frames:=0
var last_tick:=0
var worst:=0.0
var drops33:=0
var drops50:=0
var drops100:=0
var load_us:=0
var report_text:=""
var report_path:=""
var fixture: Dictionary={}
var shader_guard: Dictionary={}
var ci:=false
var ci_done:=false
var diagnostic_mode:="normal"
var route_seconds:=TEST_SECONDS
var duration:=TEST_SECONDS
var warmup:=WARMUP
var frame_count:=0
var sum_ms:=0.0
var display_elapsed:=0.0
var start_clock:=0
var measure_clock:=0
var warmup_frames:=0
var actual_warmup_s:=0.0
var max_draws:=0
var max_primitives:=0
var stick: Control
var moved_m:=0.0
var yaw:=0.0
var pitch:=-.06
var profile:=0
var profile_choice: OptionButton
var input_events:=0
var ci_input_checked:=false
var ground_misses:=0
var report_profiles: Array[Dictionary]=[]
var diagnostic: RefCounted
var diagnostic_button: Button
var moving_button: Button
var stall_events: Array[Dictionary]=[]
var focus_events: Array[Dictionary]=[]
var previous_pos:=Vector3.ZERO
var previous_cell:=Vector2i.ZERO

func _ready() -> void:
	Engine.max_fps=60
	ci=OS.get_environment("STOCK_WALK_CI")=="1"
	if ci:
		duration=8.0
		warmup=3.0
		diagnostic_mode=OS.get_environment("STOCK_BENCH_MODE")
		if diagnostic_mode not in ["normal","stationary","no_collision","single_thread","unmodified"]:
			diagnostic_mode="normal"
	var decoded: Variant=JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join("manifest.json")))
	if not decoded is Dictionary:
		push_error("STOCK_BENCH_FAIL missing world")
		get_tree().quit(1)
		return
	fixture=decoded
	var begin:=Time.get_ticks_usec()
	terrain=Terrain3D.new()
	terrain.material=Terrain3DMaterial.new()
	terrain.material.world_background=Terrain3DMaterial.NONE
	terrain.material.max_regions=64
	terrain.vertex_spacing=.25
	terrain.mesh_size=48
	terrain.mesh_lods=7
	terrain.collision_mode=0 if ci and diagnostic_mode=="no_collision" else 1
	terrain.free_editor_textures=false
	terrain.data_directory=DIR
	# Neutral stock texture slot, baked terrain color map supplies actual landscape color.
	var asset:=Terrain3DTextureAsset.new()
	asset.name="Valley neutral"
	var albedo:=Image.create(16,16,false,Image.FORMAT_RGBA8)
	albedo.fill(Color(.78,.78,.78,.5))
	albedo.generate_mipmaps()
	var normal:=Image.create(16,16,false,Image.FORMAT_RGBA8)
	normal.fill(Color(.5,.5,1.0,.85))
	normal.generate_mipmaps()
	asset.albedo_texture=ImageTexture.create_from_image(albedo)
	asset.normal_texture=ImageTexture.create_from_image(normal)
	terrain.assets=Terrain3DAssets.new()
	terrain.assets.set_texture_asset(0,asset)
	add_child(terrain)
	# This flight scene never uses GPU pointer picking. Do not render its
	# unused 2x2 depth-read target; stock editor picking remains unchanged.
	var pick:=terrain.get_node_or_null("MouseViewport") as SubViewport
	if pick!=null:
		pick.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if diagnostic_mode!="unmodified":
		shader_guard=MobileProfile.apply(terrain)
		if not shader_guard.get("ok",false):
			push_error("STOCK_BENCH_FAIL shader guard "+str(shader_guard))
			get_tree().quit(1)
			return
		print("STOCK_SHADER_BOUNDS_OK ",JSON.stringify(shader_guard))
		print("STOCK_MOBILE_DEFAULT_OK ",shader_guard.get("profile",""))
	load_us=Time.get_ticks_usec()-begin
	camera=$Camera3D
	if terrain.data.get_region_count()!=16 or terrain.region_size!=512:
		push_error("STOCK_BENCH_FAIL incorrect loaded regions")
		get_tree().quit(1)
		return
	terrain.set_camera(camera)
	_spawn()
	_build_ui()
	last_tick=Time.get_ticks_usec()
	if ci:
		start()
	elif OS.get_environment("STOCK_WALK_DIAG_CI")=="1":
		diagnostic.run.call_deferred()
	elif OS.get_environment("STOCK_WALK_MOVE_CI")=="1":
		diagnostic.run_moving.call_deferred()

func _build_ui() -> void:
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	var panel:=PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	panel.position=Vector2(12,12)
	canvas.add_child(panel)
	var v:=VBoxContainer.new()
	panel.add_child(v)
	hud=Label.new()
	v.add_child(hud)
	status=Label.new()
	status.text="Sol joystick: yürü · Sağ ekran: bak\n45 sn rapor / erken bitir"
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.x=270
	v.add_child(status)
	var line:=HBoxContainer.new()
	v.add_child(line)
	start_button=_button(line,"Başlat",start)
	stop_button=_button(line,"Bitir",finish)
	copy_button=_button(line,"JSON kopyala",func(): DisplayServer.clipboard_set(report_text))
	stop_button.disabled=true
	copy_button.disabled=true
	profile_choice=OptionButton.new()
	for label in ["Mobil V2 · 48 / 7 (varsayılan)","Masaüstü · referans","Mobil V2 · 16 / 9 LOD deneyi","Mobil · arazi çizimi yok","Mobil · fizik yok","Mobil V1 · referans","Mobil V2 · 32 / 8","Mobil V2 · tek malzeme","Mobil V2 · tam fizik 48 / 7","Mobil V2 · tam fizik 16 / 9 (deney)"]:
		profile_choice.add_item(label)
	v.add_child(profile_choice)
	profile_choice.item_selected.connect(_profile_changed)
	_button(v,"Başlangıca dön",func():
		if diagnostic==null or not diagnostic.active:
			_spawn())
	stick=Stick.new()
	canvas.add_child(stick)
	diagnostic=Diagnostic.new(self)
	diagnostic_button=_button(v,"Otomatik darboğaz testi",diagnostic.run)
	moving_button=_button(v,"Hareket / donma testi",diagnostic.run_moving)

func _button(parent: Control,title: String,callback: Callable) -> Button:
	var b:=Button.new()
	b.text=title
	b.custom_minimum_size.y=44
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _spawn() -> void:
	var x:=280.0
	var z:=55.0
	var h: float=terrain.data.get_height(Vector3(x,0,z))
	camera.position=Vector3(x,h+1.7,z)
	yaw=PI
	pitch=-.06
	camera.rotation=Vector3(pitch,yaw,0.0)
	if is_instance_valid(stick):
		stick.reset()

func _profile_changed(index: int) -> void:
	if running:
		return
	profile=index
	terrain.visible=index!=3
	terrain.collision_mode=0 if index==4 else (3 if index in [8,9] else 1)
	terrain.mesh_size=16 if index in [2,9] else (32 if index==6 else 48)
	terrain.mesh_lods=9 if index in [2,9] else (8 if index==6 else 7)
	shader_guard=BoundsGuard.apply(terrain.material,terrain.data.get_region_count(),true) if index==1 else MobileProfile.apply(terrain,"v1" if index==5 else ("single" if index==7 else "v2"))
	if not shader_guard.get("ok",false):
		push_error("STOCK_BENCH_FAIL profile shader")
	_spawn()
	status.text="Profil %d hazır. Aynı başlangıç noktasından test et."%index
	if index in [8,9]:
		status.text+=" · Tam çarpışma"

func _input(event: InputEvent) -> void:
	if is_instance_valid(stick) and (diagnostic==null or not diagnostic.active) and stick.consume(event):
		input_events+=1
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_IN,NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_RESUMED] and running:
		focus_events.append({"notification":what,"t_ms":float(Time.get_ticks_usec()-start_clock)/1000.0})
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(stick):
		stick.reset()

func _walk(delta: float) -> void:
	var look: Vector2=stick.look_delta
	stick.look_delta=Vector2.ZERO
	yaw-=look.x*.003
	pitch=clampf(pitch-look.y*.003,-1.35,1.35)
	camera.rotation=Vector3(pitch,yaw,0.0)
	var axis: Vector2=stick.axis
	if not ci:
		axis+=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	axis=axis.limit_length(1.0)
	var direction:=Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw)
	var old:=camera.position
	var target:=old+direction*6.0*minf(delta,.25)
	target.x=clampf(target.x,2.0,509.0)
	target.z=clampf(target.z,2.0,509.0)
	var h: float=terrain.data.get_height(target)
	if not is_finite(h):
		ground_misses+=1
		return
	target.y=h+1.7
	camera.position=target
	if running and measure_clock!=0:
		moved_m+=Vector2(target.x-old.x,target.z-old.z).length()

func _ci_touch_test() -> void:
	# Exercise the actual touch handler with two independent finger IDs.
	var at:=Vector2(105,stick.size.y-105)
	var down:=InputEventScreenTouch.new()
	down.index=1
	down.pressed=true
	down.position=at
	_input(down)
	var drag:=InputEventScreenDrag.new()
	drag.index=1
	drag.position=at+Vector2(0,-65)
	drag.relative=Vector2(0,-65)
	_input(drag)
	var look:=InputEventScreenTouch.new()
	look.index=2
	look.pressed=true
	look.position=Vector2(stick.size.x*.75,stick.size.y*.6)
	_input(look)
	var look_drag:=InputEventScreenDrag.new()
	look_drag.index=2
	look_drag.position=look.position+Vector2(15,0)
	look_drag.relative=Vector2(15,0)
	_input(look_drag)
	look.pressed=false
	_input(look)
	ci_input_checked=stick.finger==1 and stick.look_finger==-1 and stick.axis.y<-.5 and stick.look_delta.x>0.0
	if not ci_input_checked:
		push_error("STOCK_BENCH_FAIL joystick routing")
		get_tree().quit(1)

func start() -> void:
	if running or (diagnostic!=null and diagnostic.active):
		return
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	frames.clear()
	seconds.clear()
	stall_events.clear()
	focus_events.clear()
	previous_pos=camera.position
	previous_cell=_collision_cell(camera.position)
	moved_m=0.0
	ground_misses=0
	input_events=0
	profile_choice.disabled=true
	diagnostic_button.disabled=true
	moving_button.disabled=true
	elapsed=0.0
	second_elapsed=0.0
	second_frames=0
	worst=0.0
	drops33=0
	drops50=0
	drops100=0
	frame_count=0
	sum_ms=0.0
	max_draws=0
	max_primitives=0
	report_text=""
	report_path=""
	running=true
	start_clock=Time.get_ticks_usec()
	measure_clock=0
	warmup_frames=0
	actual_warmup_s=0.0
	last_tick=start_clock
	print("STOCK_BENCH_START warmup=",warmup," duration=",duration," mode=",diagnostic_mode," collision=",terrain.collision_mode," route_seconds=",route_seconds)
	start_button.disabled=true
	stop_button.disabled=false
	copy_button.disabled=true
	status.text="Isınma · %.0f sn"%warmup

func _process(_delta: float) -> void:
	if not is_instance_valid(hud):
		return
	var now:=Time.get_ticks_usec()
	var dt: float=float(now-last_tick)/1000.0
	last_tick=now
	display_elapsed+=dt
	if ci and running and measure_clock!=0 and not ci_input_checked:
		_ci_touch_test()
	if diagnostic==null or not diagnostic.active:
		_walk(dt/1000.0)
	if running:
		if measure_clock==0:
			warmup_frames+=1
			actual_warmup_s=float(now-start_clock)/1000000.0
			if actual_warmup_s>=warmup and warmup_frames>=12:
				measure_clock=now
				elapsed=0.0
				print("STOCK_BENCH_MEASURE warmup_actual_s=",actual_warmup_s," warmup_frames=",warmup_frames)
			else:
				if display_elapsed>=250.0:
					status.text="Isınma · %.1f sn / %d kare"%[actual_warmup_s,warmup_frames]
		else:
			elapsed=float(now-measure_clock)/1000000.0
			var cell:=_collision_cell(camera.position)
			if dt>50.0:
				stall_events.append({"t_s":elapsed,"frame_ms":dt,"camera_before":[previous_pos.x,previous_pos.y,previous_pos.z],"camera_now":[camera.position.x,camera.position.y,camera.position.z],"cell_before":[previous_cell.x,previous_cell.y],"cell_now":[cell.x,cell.y],"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())})
			previous_pos=camera.position
			previous_cell=cell
			frames.append(dt)
			frame_count+=1
			sum_ms+=dt
			worst=maxf(worst,dt)
			drops33+=int(dt>33.333)
			drops50+=int(dt>50.0)
			drops100+=int(dt>100.0)
			second_elapsed+=dt
			second_frames+=1
			if second_elapsed>=1000.0:
				var draws:=int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				var primitives:=int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
				max_draws=maxi(max_draws,draws)
				max_primitives=maxi(max_primitives,primitives)
				seconds.append({"t_s":elapsed,"fps":1000.0*second_frames/second_elapsed,"camera_position":[camera.position.x,camera.position.y,camera.position.z],"camera_rotation_deg":[camera.rotation_degrees.x,camera.rotation_degrees.y,camera.rotation_degrees.z],"movement_total_m":moved_m,"draws":draws,"primitives":primitives,"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()),"render_gpu_ms":RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())})
				second_elapsed=0.0
				second_frames=0
			# Manual touch input stays active throughout the measurement.
			if elapsed>=duration:
				finish()
			elif display_elapsed>=250.0:
				status.text="Test: %.1f / %.0f sn"%[elapsed,duration]
	if display_elapsed>=250.0:
		display_elapsed=0.0
		hud.text="FPS %d | Ort %.1f\nKare %.1f ms | En kötü %.1f ms\n33 ms üstü: %d | 50 ms: %d | 100 ms: %d"%[Engine.get_frames_per_second(),1000.0*frame_count/maxf(sum_ms,1.0),dt,worst,drops33,drops50,drops100]

func _collision_cell(pos: Vector3) -> Vector2i:
	var step: float=terrain.vertex_spacing*terrain.collision_shape_size
	return Vector2i(floori(pos.x/step+.5),floori(pos.z/step+.5))

func _percentile(sorted: Array[float],q: float) -> float:
	return sorted[clampi(ceili(sorted.size()*q)-1,0,sorted.size()-1)] if not sorted.is_empty() else 0.0

func finish() -> void:
	if not running:
		return
	running=false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),false)
	start_button.disabled=false
	stop_button.disabled=true
	profile_choice.disabled=false
	diagnostic_button.disabled=false
	moving_button.disabled=false
	var sorted: Array[float]=frames.duplicate()
	sorted.sort()
	if sorted.is_empty():
		status.text="Ölçüm yok; tekrar başlat."
		print("STOCK_BENCH_EMPTY warmup_frames=",warmup_frames," elapsed=",elapsed)
		if ci:
			get_tree().quit(1)
		return
	var slow_n:=maxi(1,ceili(sorted.size()*.01))
	var slow_sum:=0.0
	for i in range(sorted.size()-slow_n,sorted.size()):
		slow_sum+=sorted[i]
	var p: Dictionary={"schema":"stock-valley-walk-v3","stall_events":stall_events,"focus_events":focus_events,"collision_shape_size":terrain.collision_shape_size,"collision_radius":terrain.collision_radius,"profile":profile,"movement_m":moved_m,"ground_misses":ground_misses,"touch_events":input_events,"camera_control":"manual_ground_follow","terrain_visible":terrain.visible,"complete":measure_clock!=0 and elapsed>=duration,"warmup_s":warmup,"actual_warmup_s":actual_warmup_s,"warmup_frames":warmup_frames,"target_duration_s":duration,"measured_s":sum_ms/1000.0,"frames":frame_count,"avg_fps":1000.0*frame_count/sum_ms,"mean_ms":sum_ms/frame_count,"p50_ms":_percentile(sorted,.5),"p95_ms":_percentile(sorted,.95),"p99_ms":_percentile(sorted,.99),"max_ms":worst,"one_percent_low_fps":1000.0*slow_n/maxf(slow_sum,.001),"frames_over_33ms":drops33,"frames_over_50ms":drops50,"frames_over_100ms":drops100,"draw_calls_peak_sampled":max_draws,"primitives_peak_sampled":max_primitives,"load_us":load_us,"world":fixture,"shader_guard":shader_guard,"godot":Engine.get_version_info(),"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"viewport_size":[get_viewport().size.x,get_viewport().size.y],"scale_3d":get_viewport().scaling_3d_scale,"fps_cap":Engine.max_fps,"mesh_size":terrain.mesh_size,"mesh_lods":terrain.mesh_lods,"collision_mode":terrain.collision_mode,"texture_materials":1,"frame_ms":frames,"per_second":seconds,"ci_software":ci,"diagnostic_mode":diagnostic_mode,"route_seconds":0.0}
	report_text=JSON.stringify(p)
	report_path="user://Terrain3D_Valley_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	var file:=FileAccess.open(report_path,FileAccess.WRITE)
	if file==null:
		status.text="Rapor kaydedilemedi; JSON kopyala."
	else:
		file.store_string(report_text)
		file.close()
		status.text="Bitti: %.2f FPS · p95 %.2f ms\n%s"%[float(p.avg_fps),float(p.p95_ms),ProjectSettings.globalize_path(report_path)]
	copy_button.disabled=false
	print("STOCK_BENCH_REPORT ",JSON.stringify({"frames":frame_count,"fps":p.avg_fps,"p95_ms":p.p95_ms,"complete":p.complete,"ci":ci,"saved":file!=null}))
	if ci:
		print("STOCK_WALK_INPUT_OK ",ci_input_checked," distance_m=",moved_m," ground_misses=",ground_misses)
		get_tree().quit(0 if file!=null and frame_count>0 and p.complete and ci_input_checked and moved_m>1.0 and ground_misses==0 else 1)
