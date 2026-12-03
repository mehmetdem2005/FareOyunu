extends "res://pbr_exact_walk.gd"

const O_MARKER="res://grass_ground/pbr_exact/visibility_verified.json"

func _ready() -> void:
	super._ready()
	if OS.get_environment("STOCK_O1_CI")=="1":
		_run_visibility_probe.call_deferred()

func _o_apply(mask: int) -> void:
	# One rebuild after all flags are set; do not churn mesh per flag.
	batch_enabled=bool(mask & 1)
	bounds_enabled=bool(mask & 2)
	strips_requested=not bool(mask & 4)
	terrain.set_meta("mobile_pair_tiles",batch_enabled)
	terrain.set_meta("stock_static_bounds_verified",bounds_enabled)
	terrain.set_meta("stock_native_mode",7 if bounds_enabled else 3)
	terrain.set_meta("mobile_tile_strips",strips_requested)
	var lods: int=terrain.mesh_lods
	terrain.mesh_lods=lods+1
	terrain.mesh_lods=lods

func _o_pose(index: int) -> void:
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(3,3,PI),Vector3(509,509,0),Vector3(256.125,256.375,PI*.25),Vector3(280,55,PI),Vector3(256,256,PI*.25)]
	var p:=poses[index]
	_pose(p.x,p.y,p.z)
	if index==5:
		camera.position.y=terrain.data.get_height(Vector3(p.x,0,p.y))+.25
		camera.rotation.x=-.65
	elif index==6:
		camera.position.y=terrain.data.get_height(Vector3(p.x,0,p.y))+35.0
		camera.rotation.x=-.85

func _o_active(mask: int, stats: Dictionary) -> bool:
	return bool(stats.get("pair_tiles",false))==bool(mask&1) and bool(stats.get("tile_strips",false))==not bool(mask&4) and int(stats.get("mode",-1))==(7 if bool(mask&2) else 3)

func _o_sample(rid: RID) -> Dictionary:
	for i in range(12):
		await RenderingServer.frame_post_draw
	var gpu: Array[float]=[]
	var cpu: Array[float]=[]
	var wall: Array[float]=[]
	var draws: Array[float]=[]
	var prims: Array[float]=[]
	var last:=Time.get_ticks_usec()
	for i in range(16):
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		wall.append(float(now-last)/1000.0)
		last=now
		var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
		if is_finite(g) and g>0.0:
			gpu.append(g)
		if is_finite(c) and c>0.0:
			cpu.append(c)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	return {"gpu":_k5_stats(gpu),"cpu":_k5_stats(cpu),"frame":_k5_stats(wall),"draws":diagnostic._avg(draws),"primitives":diagnostic._avg(prims)}

func _run_visibility_probe() -> void:
	if not k4_verified or not _build_surface() or not _build_bounds():
		push_error("STOCK_GRASS_FAIL O resource guard")
		get_tree().quit(1)
		return
	native_active=true
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid:=get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	static_enabled=true
	surface_enabled=true
	slim_enabled=true
	albedo_only=false
	atlas_enabled=false
	exact_enabled=true
	exact_variant="k4"
	_apply_material()
	var accepted: Dictionary={}
	var counts: Dictionary={}
	for mask in range(8):
		accepted[str(mask)]=true
		counts[str(mask)]=0
	for pose in range(7):
		_o_pose(pose)
		_o_apply(0)
		await _settle()
		var reference:=await _image()
		var base_stats: Dictionary=terrain.get_meta("stock_native_stats",{}).duplicate(true)
		if not _o_active(0,base_stats):
			push_error("STOCK_GRASS_FAIL O baseline flags")
			get_tree().quit(1)
			return
		for mask in range(8):
			_o_apply(mask)
			await _settle()
			var diff:=_diff(reference,await _image())
			var stats: Dictionary=terrain.get_meta("stock_native_stats",{}).duplicate(true)
			diff["mask"]=mask
			diff["pose"]=pose
			diff["active"]=_o_active(mask,stats)
			diff["native"]=stats
			diff["draws"]=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			diff["primitives"]=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			print("STOCK_O_VISUAL ",JSON.stringify(diff))
			counts[str(mask)]=int(counts[str(mask)])+1
			accepted[str(mask)]=bool(accepted[str(mask)]) and int(diff.get("max_delta",999))<=1 and bool(diff.active)
	# Counterbalance ordering and separate capture/readback from the timing loop.
	for pose in [0,5]:
		_o_pose(pose)
		for order in [[0,1,2,3,4,5,6,7],[7,6,5,4,3,2,1,0]]:
			for mask in order:
				_o_apply(mask)
				await _settle()
				var result:=await _o_sample(rid)
				result["mask"]=mask
				result["pose"]=pose
				result["native"]=terrain.get_meta("stock_native_stats",{}).duplicate(true)
				result["active"]=_o_active(mask,result.native)
				result["ci_software"]=true
				print("STOCK_O_GPU ",JSON.stringify(result))
	_o_apply(0)
	_apply_material()
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var verified: Array[int]=[]
	for mask in range(8):
		if accepted[str(mask)] and int(counts[str(mask)])==7:
			verified.append(mask)
	var f:=FileAccess.open(O_MARKER,FileAccess.WRITE)
	if f==null:
		push_error("STOCK_GRASS_FAIL O marker")
		get_tree().quit(1)
		return
	f.store_string(JSON.stringify({"verified":verified,"counts":counts,"k4_hash":grass_shader.code.sha256_text(),"max_allowed_delta":1,"scope":"immutable fixture only"}))
	f.close()
	print("STOCK_O_DECISION ",JSON.stringify({"accepted":accepted,"counts":counts,"verified":verified}))
	print("STOCK_O_READY")
	get_tree().quit(0)
