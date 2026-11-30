extends Node3D
const DIR:="res://mountain_data"
const BoundsGuard=preload("res://stock_shader_bounds.gd")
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

func _ready() -> void:
	Engine.max_fps=60
	ci=OS.get_environment("STOCK_BENCH_CI")=="1"
	if ci:
		duration=12.0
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
	add_child(terrain)
	# This flight scene never uses GPU pointer picking. Do not render its
	# unused 2x2 depth-read target; stock editor picking remains unchanged.
	var pick:=terrain.get_node_or_null("MouseViewport") as SubViewport
	if pick!=null:
		pick.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if diagnostic_mode!="unmodified":
		shader_guard=BoundsGuard.apply(terrain.material)
		if not shader_guard.get("ok",false):
			push_error("STOCK_BENCH_FAIL shader guard "+str(shader_guard))
			get_tree().quit(1)
			return
		print("STOCK_SHADER_BOUNDS_OK ",JSON.stringify(shader_guard))
	load_us=Time.get_ticks_usec()-begin
	camera=$Camera3D
	if terrain.data.get_region_count()!=16 or terrain.region_size!=512:
		push_error("STOCK_BENCH_FAIL incorrect loaded regions")
		get_tree().quit(1)
		return
	terrain.set_camera(camera)
	_camera_at(0.0)
	_build_ui()
	last_tick=Time.get_ticks_usec()
	if ci:
		start()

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
	status.text="Hazır · Testi başlat (45 sn)"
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

func _button(parent: Control,title: String,callback: Callable) -> Button:
	var b:=Button.new()
	b.text=title
	b.custom_minimum_size.y=44
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _camera_at(t: float) -> void:
	var a: float=t*TAU
	var x: float=256.0+182.0*cos(a)
	var z: float=256.0+182.0*sin(a)
	var ground: float=terrain.data.get_height(Vector3(x,0,z))
	if not is_finite(ground):
		ground=100.0
	camera.position=Vector3(x,ground+24.0+9.0*sin(a*2.0),z)
	camera.look_at(Vector3(256.0,45.0,256.0),Vector3.UP)

func start() -> void:
	if running:
		return
	frames.clear()
	seconds.clear()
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
	if running:
		if measure_clock==0:
			warmup_frames+=1
			actual_warmup_s=float(now-start_clock)/1000000.0
			if actual_warmup_s>=warmup and warmup_frames>=12:
				measure_clock=now
				elapsed=0.0
				print("STOCK_BENCH_MEASURE warmup_actual_s=",actual_warmup_s," warmup_frames=",warmup_frames)
			else:
				status.text="Isınma · %.1f sn / %d kare"%[actual_warmup_s,warmup_frames]
		else:
			elapsed=float(now-measure_clock)/1000000.0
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
				seconds.append({"t_s":elapsed,"fps":1000.0*second_frames/second_elapsed,"draws":draws,"primitives":primitives,"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0})
				second_elapsed=0.0
				second_frames=0
			# CI traverses the same route at the same speed as the device test.
			if diagnostic_mode!="stationary":
				_camera_at(clampf(elapsed/route_seconds,0.0,1.0))
			if elapsed>=duration:
				finish()
			else:
				status.text="Test: %.1f / %.0f sn"%[elapsed,duration]
	if display_elapsed>=250.0:
		display_elapsed=0.0
		hud.text="FPS %d | Ort %.1f\nKare %.1f ms | En kötü %.1f ms\n33 ms üstü: %d | 50 ms: %d | 100 ms: %d"%[Engine.get_frames_per_second(),1000.0*frame_count/maxf(sum_ms,1.0),dt,worst,drops33,drops50,drops100]

func _percentile(sorted: Array[float],q: float) -> float:
	return sorted[clampi(ceili(sorted.size()*q)-1,0,sorted.size()-1)] if not sorted.is_empty() else 0.0

func finish() -> void:
	if not running:
		return
	running=false
	start_button.disabled=false
	stop_button.disabled=true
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
	var p: Dictionary={"schema":"stock-mountain-v1","complete":measure_clock!=0 and elapsed>=duration,"warmup_s":warmup,"actual_warmup_s":actual_warmup_s,"warmup_frames":warmup_frames,"target_duration_s":duration,"measured_s":sum_ms/1000.0,"frames":frame_count,"avg_fps":1000.0*frame_count/sum_ms,"mean_ms":sum_ms/frame_count,"p50_ms":_percentile(sorted,.5),"p95_ms":_percentile(sorted,.95),"p99_ms":_percentile(sorted,.99),"max_ms":worst,"one_percent_low_fps":1000.0*slow_n/maxf(slow_sum,.001),"frames_over_33ms":drops33,"frames_over_50ms":drops50,"frames_over_100ms":drops100,"draw_calls_peak_sampled":max_draws,"primitives_peak_sampled":max_primitives,"load_us":load_us,"world":fixture,"shader_guard":shader_guard,"godot":Engine.get_version_info(),"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"viewport_size":[get_viewport().size.x,get_viewport().size.y],"scale_3d":get_viewport().scaling_3d_scale,"fps_cap":Engine.max_fps,"mesh_size":terrain.mesh_size,"mesh_lods":terrain.mesh_lods,"collision_mode":terrain.collision_mode,"texture_materials":0,"frame_ms":frames,"per_second":seconds,"ci_software":ci,"diagnostic_mode":diagnostic_mode,"route_seconds":route_seconds}
	report_text=JSON.stringify(p)
	report_path="user://Terrain3D_Mountain_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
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
		get_tree().quit(0 if file!=null and frame_count>0 and p.complete else 1)
