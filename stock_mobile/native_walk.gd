extends "res://valley_walk.gd"

var native_button: Button
var native_active:=false
var native_ci:=false

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(moving_button):
		return
	# Upstream behavior remains default until explicit opt-in.
	terrain.set_meta("stock_native_mode",0)
	native_button=_button(moving_button.get_parent(),"Native clipmap A/B",run_native)
	native_ci=OS.get_environment("STOCK_NATIVE_CI")=="1"
	if native_ci:
		run_native.call_deferred()

func _walk(delta: float) -> void:
	if not native_active:
		super._walk(delta)

func _pose(x: float,z: float,angle: float) -> void:
	var h: float=terrain.data.get_height(Vector3(x,0,z))
	camera.position=Vector3(x,h+1.7,z)
	camera.rotation=Vector3(-.06,angle,0)

func _settle() -> void:
	for i in range(3):
		await get_tree().physics_frame
	for i in range(3):
		await RenderingServer.frame_post_draw

func _image() -> Image:
	await RenderingServer.frame_post_draw
	var im:=get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im

func _diff(a: Image,b: Image) -> Dictionary:
	var aa:=a.get_data()
	var bb:=b.get_data()
	if aa.size()!=bb.size():
		return {"ok":false,"reason":"size"}
	var changed:=0
	var max_delta:=0
	var sum:=0
	for i in range(aa.size()):
		var v:=absi(int(aa[i])-int(bb[i]))
		changed+=int(v>0)
		max_delta=maxi(max_delta,v)
		sum+=v
	return {"ok":changed==0,"changed_channels":changed,"max_delta":max_delta,"mean_delta":float(sum)/maxi(aa.size(),1),"channels":aa.size()}

func run_native() -> void:
	if native_active or running or diagnostic.active:
		return
	native_active=true
	start_button.disabled=true
	profile_choice.disabled=true
	diagnostic_button.disabled=true
	moving_button.disabled=true
	native_button.disabled=true
	copy_button.disabled=true
	stick.reset()
	var panel:=hud.get_parent().get_parent() as Control
	var saved_pose:=camera.global_transform
	var saved_profile:=profile
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var saved_collision: int=terrain.collision_mode
	_profile_changed(0)
	terrain.collision_mode=1
	var vp:=get_viewport()
	var rid:=vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var failure: String=""
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(256,256,PI*.25),Vector3(3,3,PI),Vector3(509,509,0),Vector3(127.75,128,PI*.5)]
	var images: Array[Image]=[]
	for mode in [0,1,2,3,0]:
		terrain.set_meta("stock_native_mode",mode)
		# Full image comparison; UI hidden, no readback in timing interval.
		panel.hide()
		stick.hide()
		for p in poses:
			_pose(p.x,p.y,p.z)
			await _settle()
			var im: Image=await _image()
			if rows.is_empty():
				images.append(im)
			else:
				var check: Dictionary=_diff(images[poses.find(p)],im)
				check["mode"]=mode
				check["pose"]=[p.x,p.y,p.z]
				visuals.append(check)
				print("STOCK_NATIVE_VISUAL ",JSON.stringify(check))
				if not check.ok:
					failure="visual mismatch mode "+str(mode)
		panel.show()
		stick.show()
		_pose(280,55,PI)
		await _settle()
		var initial: Dictionary=terrain.get_meta("stock_native_stats",{})
		if initial.is_empty() or int(initial.get("mode",-1))!=mode:
			failure="native binary missing or mode not applied"
			break
		var frames_ms: Array[float]=[]
		var primitives: Array[float]=[]
		var draws: Array[float]=[]
		var physics: Array[float]=[]
		var gpu_ms: Array[float]=[]
		var cpu_ms: Array[float]=[]
		var start_us:=Time.get_ticks_usec()
		var last_us:=start_us
		var seconds_limit: float=5.0 if native_ci else 20.0
		while true:
			await get_tree().process_frame
			var now:=Time.get_ticks_usec()
			var time_s:=float(now-start_us)/1000000.0
			frames_ms.append(float(now-last_us)/1000.0)
			last_us=now
			primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
			var gt:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var ct:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(gt) and gt>0.0:
				gpu_ms.append(gt)
			if is_finite(ct) and ct>0.0:
				cpu_ms.append(ct)
			if time_s>=seconds_limit:
				break
			_pose(280+8*sin(time_s*.35),55+time_s*6,PI+.18*sin(time_s*.45))
		var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
		var mean: float=float(diagnostic._avg(frames_ms))
		var row: Dictionary={"mode":mode,"fps":1000.0/mean,"frame_mean_ms":mean,"p95_ms":diagnostic._p95(frames_ms),"max_ms":frames_ms.max(),"primitives_mean":diagnostic._avg(primitives),"draws_mean":diagnostic._avg(draws),"physics_mean_ms":diagnostic._avg(physics),"gpu_ms":diagnostic._avg(gpu_ms),"gpu_n":gpu_ms.size(),"cpu_ms":diagnostic._avg(cpu_ms),"native":stats,"transform_writes_delta":int(stats.get("transform_writes",0))-int(initial.get("transform_writes",0)),"transform_skipped_delta":int(stats.get("transform_skipped",0))-int(initial.get("transform_skipped",0)),"frame_ms":frames_ms}
		rows.append(row)
		print("STOCK_NATIVE_CASE ",JSON.stringify(row))
		if mode in [1,3] and row.transform_skipped_delta<=0:
			failure="no redundant transforms skipped"
		if mode in [2,3] and int(stats.get("culled",0))<=0:
			failure="no empty segments culled"
		if not failure.is_empty():
			break
	terrain.set_meta("stock_native_mode",0)
	_profile_changed(saved_profile)
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var result: Dictionary={"schema":"stock-native-ab-v1","complete":rows.size()==5 and failure.is_empty(),"failure":failure,"cases":rows,"visuals":visuals,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"viewport":[vp.size.x,vp.size.y],"world":fixture,"ci_software":native_ci}
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_native_ab.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	status.text="Native A/B: "+str(rows.size())+"/5 · JSON kopyala"
	start_button.disabled=false
	profile_choice.disabled=false
	diagnostic_button.disabled=false
	moving_button.disabled=false
	native_button.disabled=false
	copy_button.disabled=false
	native_active=false
	print("STOCK_NATIVE_DONE cases=",rows.size()," complete=",result.complete," saved=",file!=null)
	if native_ci:
		get_tree().quit(0 if result.complete and file!=null else 1)
