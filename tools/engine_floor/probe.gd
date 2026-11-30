extends Node
var label: Label
var button: Button
var progress: ProgressBar
var world: Node3D
var camera: Camera3D
var running := false
var focus_events := 0

func _ready() -> void:
	Engine.max_fps = 60
	world = Node3D.new()
	add_child(world)
	camera = Camera3D.new()
	world.add_child(camera)
	camera.current = false
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.47, 0.60)
	world.add_child(env)
	var ui := CanvasLayer.new()
	add_child(ui)
	var panel := VBoxContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(320, 0)
	ui.add_child(panel)
	label = Label.new()
	label.text = "TerraForge motor taban testi — arazi yok"
	panel.add_child(label)
	progress = ProgressBar.new()
	progress.max_value = 100
	panel.add_child(progress)
	button = Button.new()
	button.text = "FPS testini başlat"
	panel.add_child(button)
	button.pressed.connect(_run)
	get_window().focus_exited.connect(func(): focus_events += 1)
	if "--tf-ci" in OS.get_cmdline_user_args():
		call_deferred("_run")

func _stats(samples: Array[float]) -> Dictionary:
	var ordered := samples.duplicate()
	ordered.sort()
	var n := ordered.size()
	var total := 0.0
	var late := 0
	for sample in ordered:
		total += sample
		if sample > 20.0:
			late += 1
	return {"n":n, "fps":1000.0*n/total, "mean_ms":total/n, "p50_ms":ordered[ceili(n*.5)-1], "p95_ms":ordered[ceili(n*.95)-1], "p99_ms":ordered[ceili(n*.99)-1], "max_ms":ordered[-1], "over20_pct":100.0*late/n}

func _run() -> void:
	if running:
		return
	running = true
	button.disabled = true
	focus_events = 0
	var ci := "--tf-ci" in OS.get_cmdline_user_args()
	var version := Engine.get_version_info()
	var expected_minor := int(ProjectSettings.get_setting("tf_probe/expected_minor", -1))
	var expected_patch := int(ProjectSettings.get_setting("tf_probe/expected_patch", -1))
	var expected_status := str(ProjectSettings.get_setting("tf_probe/expected_status", ""))
	var expected_renderer := str(ProjectSettings.get_setting("tf_probe/expected_renderer", ""))
	var expected_driver := str(ProjectSettings.get_setting("tf_probe/expected_driver", ""))
	var identity_ok := int(version["major"]) == 4 and int(version["minor"]) == expected_minor and int(version["patch"]) == expected_patch and str(version["status"]) == expected_status and RenderingServer.get_current_rendering_method() == expected_renderer and RenderingServer.get_current_rendering_driver_name() == expected_driver
	var report := {"schema":1,"engine":version,"identity_ok":identity_ok,"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"gpu_api":RenderingServer.get_video_adapter_api_version(),"device":OS.get_model_name(),"os":OS.get_name(),"frame_pacing":ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing"),"swappy":ProjectSettings.get_setting("display/window/frame_pacing/android/swappy_mode"),"refresh_hz":DisplayServer.screen_get_refresh_rate(),"viewport":str(get_viewport().get_visible_rect().size),"ci_functional_only":ci,"cases":[]}
	var cases := ["A_UI_60", "B_CLEAR_3D_60", "A_UI_REPEAT_60", "C_UI_UNCAPPED", "A_UI_FINAL_60"]
	for i in range(cases.size()):
		camera.current = i == 1
		if i != 1:
			camera.clear_current(false)
		Engine.max_fps = 0 if i == 3 else 60
		label.text = "%d/5 %s — hazırlık" % [i+1,cases[i]]
		var warm := Time.get_ticks_usec()
		var count := 0
		while count < 8 or (not ci and Time.get_ticks_usec()-warm < 2000000):
			await get_tree().process_frame
			count += 1
		var samples: Array[float] = []
		var begin := Time.get_ticks_usec()
		var last := begin
		var ui_tick := begin
		var focus_false := 0
		var initial_size := get_viewport().get_visible_rect().size
		var size_changed := false
		var start_focus := focus_events
		while samples.size() < 8 or (not ci and Time.get_ticks_usec()-begin < 7000000):
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			samples.append(float(now-last)/1000.0)
			last = now
			if not get_window().has_focus():
				focus_false += 1
			if get_viewport().get_visible_rect().size != initial_size:
				size_changed = true
			if now-ui_tick >= 250000:
				ui_tick = now
				progress.value = (i+minf(1.0,float(now-begin)/7000000.0))*20.0
				label.text = "%d/5 %s | FPS %d | %.1f sn" % [i+1,cases[i],Engine.get_frames_per_second(),float(now-begin)/1000000.0]
		var row := _stats(samples)
		row.merge({"case":cases[i],"frame_ms":samples,"fps_cap":Engine.max_fps,"vsync_actual":DisplayServer.window_get_vsync_mode(),"camera_active":camera.current,"focus_false_frames":focus_false,"focus_exit_events":focus_events-start_focus,"viewport_changed":size_changed})
		report["cases"].append(row)
	Engine.max_fps = 60
	camera.clear_current(false)
	report["focus_exit_events"] = focus_events
	report["complete"] = report["cases"].size() == 5
	report["valid_identity"] = identity_ok
	var filename := "TF_EngineFloor_%d_%d_%d.json" % [expected_minor,int(ProjectSettings.get_setting("display/window/frame_pacing/android/swappy_mode",0)),int(Time.get_unix_time_from_system())]
	var path := "user://"+filename
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		label.text = "Rapor yazılamadı"
		if ci:
			get_tree().quit(1)
		running = false
		button.disabled = false
		return
	file.store_string(JSON.stringify(report))
	file.close()
	var dest := ProjectSettings.globalize_path("res://reports")
	if DirAccess.make_dir_recursive_absolute(dest) == OK and DirAccess.copy_absolute(ProjectSettings.globalize_path(path),dest.path_join(filename)) == OK:
		path = "reports/"+filename
	progress.value = 100
	label.text = "Bitti: "+path if identity_ok else "UYUMSUZ MOTOR/RENDERER: "+path
	button.disabled = false
	running = false
	if ci:
		if identity_ok and report["complete"]:
			print("TF_ENGINE_FLOOR_OK cases=5 functional_only=true")
			get_tree().quit(0)
		else:
			push_error("TF_ENGINE_FLOOR identity mismatch: "+str(report))
			get_tree().quit(1)
