extends Node3D
# Standalone disposable fixture. Never opens, writes or saves a user terrain.
# A/B/B/A compares the same native transactions and visible camera.
var _label: Label
var _start: Button
var _copy: Button
var _json := ""
var _running := false
var _ci := false
var _terrain: Node3D
var _data: Object
var _rows: Array = []

func _ready() -> void:
	_ci=OS.get_cmdline_user_args().has("--tf-ab-ci")
	var canvas:=CanvasLayer.new()
	add_child(canvas)
	var panel:=VBoxContainer.new()
	panel.position=Vector2(12,12)
	canvas.add_child(panel)
	_label=Label.new()
	_label.text="TerraForge GPU A/B | Ayrı test arazisi"
	panel.add_child(_label)
	_start=Button.new()
	_start.text="A/B testi başlat"
	_start.pressed.connect(_run)
	panel.add_child(_start)
	_copy=Button.new()
	_copy.text="JSON kopyala"
	_copy.disabled=true
	_copy.pressed.connect(func(): DisplayServer.clipboard_set(_json))
	panel.add_child(_copy)
	if _ci:
		call_deferred("_run")

func _abort(message: String) -> void:
	_label.text="Test geçersiz: "+message
	push_error("TF_CONTROLLED_AB_FAIL: "+message)
	_running=false
	_start.disabled=false
	if is_instance_valid(_terrain):
		_terrain.queue_free()
	_terrain=null
	_data=null
	if _ci:
		get_tree().quit(1)

func _warm(frames: int) -> void:
	for i in range(frames):
		await get_tree().process_frame
		await RenderingServer.frame_post_draw

func _run() -> void:
	if _running:
		return
	_running=true
	_start.disabled=true
	_copy.disabled=true
	_rows=[]
	_label.text="Test arazisi hazırlanıyor"
	var camera:=Camera3D.new()
	add_child(camera)
	camera.position=Vector3(128,85,180)
	camera.look_at(Vector3(128,0,100))
	camera.current=true
	camera.far=400
	var sun:=DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees=Vector3(-50,-30,0)
	sun.shadow_enabled=false
	_terrain=ClassDB.instantiate("Terrain3D") as Node3D
	var material:=ClassDB.instantiate("Terrain3DMaterial") as Resource
	if _terrain==null or material==null:
		_abort("native extension")
		return
	material.set("max_regions",64)
	material.set("world_background",0)
	material.set("shader_override",load("res://shaders/world_surface.gdshader"))
	material.set("shader_override_enabled",true)
	_terrain.set("material",material)
	_terrain.set("vertex_spacing",0.25)
	_terrain.set("mesh_size",16)
	_terrain.set("mesh_lods",7)
	_terrain.set("tessellation_level",0)
	_terrain.set("collision_mode",0)
	add_child(_terrain)
	_terrain.call("set_camera",camera)
	if int(_terrain.call("get_region_size"))!=512:
		_terrain.call("change_region_size",512)
	_data=_terrain.get("data")
	if not is_instance_valid(_data) or not _data.has_method("tf_set_height_tiled"):
		_abort("native tile API")
		return
	for y in range(2):
		for x in range(2):
			var reg: Resource=_data.call("add_region_blank",Vector2i(x,y),false)
			if reg==null:
				_abort("region")
				return
	_data.call("update_maps",3,true,false)
	material.call("set_shader_param","textures_enabled",false)
	for kind in ["soil","rock","sand","grass"]:
		var img:=load("res://world/"+kind+"_mips.res") as Image
		if img==null or img.is_empty():
			_abort("texture "+kind)
			return
		material.call("set_shader_param",kind+"_tex",ImageTexture.create_from_image(img))
	material.call("set_show_checkered",false)
	var recipes: Array[Dictionary]=[]
	var cases: Array[Vector3]=[Vector3(48,48,2),Vector3(64,64,2),Vector3(128,48,2),Vector3(128,128,2),Vector3(100,100,36)]
	for c in cases:
		var plan: Dictionary=_data.call("tf_plan_brush",Vector2(c.x,c.y),0,c.z,1.0,0.0)
		if not str(plan.get("error","invalid")).is_empty() or plan["changes"].is_empty():
			_abort("plan")
			return
		recipes.append(plan)
	# Snapshot all authoritative RF bytes, never read back GPU within timing.
	var baseline: Dictionary={}
	for loc: Vector2i in _data.call("get_region_locations"):
		var reg: Resource=_data.call("get_region",loc)
		var image: Image=reg.call("get_height_map")
		baseline[loc]=image.get_data()
	var modes: Array[bool]=[false,true,true,false]
	for pass_id in range(modes.size()):
		var mode:=modes[pass_id]
		if not bool(_data.call("tf_set_height_tiled",mode)) or bool(_data.call("tf_height_is_tiled"))!=mode:
			_abort("mode not supported")
			return
		_label.text="GPU A/B %d/4 — %s"%[pass_id+1,"Parçalı" if mode else "Eski"]
		await _warm(12)
		for case_id in range(recipes.size()):
			var plan:=recipes[case_id]
			# Warm-up + three measured write/restore pairs.
			for rep in range(4):
				for restore in [false,true]:
					var values: Dictionary=plan["originals"] if restore else plan["changes"]
					await get_tree().process_frame
					if bool(_data.call("tf_height_is_tiled"))!=mode:
						_abort("unexpected mode change")
						return
					var started:=Time.get_ticks_usec()
					var result: Dictionary=_data.call("tf_write_brush",values,true,true,true,false,true)
					var cpu_us:=Time.get_ticks_usec()-started
					await RenderingServer.frame_post_draw
					var frame_submit_us:=Time.get_ticks_usec()-started
					var profile: Dictionary=result.get("profile",{})
					if not str(result.get("error","invalid")).is_empty() or result["actual"]!=values or bool(profile.get("height_tiled",false))!=mode or not bool(profile.get("incremental_expected",false)):
						_abort("transaction parity or fallback")
						return
					if rep>0:
						_rows.append({"pass":pass_id,"tiled":mode,"case":case_id,"rep":rep,"restore":restore,"samples":profile["changed_samples"],"bytes":profile["layer_bytes_est"],"layers":profile["uploaded_layers"],"cpu_us":cpu_us,"publish_us":profile["publish_cpu_us"],"write_to_post_draw_us":frame_submit_us})
		for loc: Vector2i in baseline:
			var reg: Resource=_data.call("get_region",loc)
			var image: Image=reg.call("get_height_map")
			if image.get_data()!=baseline[loc]:
				_abort("restore bytes mismatch")
				return
	var report: Dictionary={"schema":1,"device":OS.get_model_name(),"os":OS.get_name(),"gpu":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"godot":Engine.get_version_info(),"viewport":str(get_viewport().size),"regions":4,"region_size":512,"spacing":0.25,"cases":[[48,48,2],[64,64,2],[128,48,2],[128,128,2],[100,100,36]],"order":["legacy","tiled","tiled","legacy"],"rows":_rows,"restored_exact":true,"notes":"Native transactions with precomputed plans. CPU wall time and write-to-frame-post-draw are not GPU completion or gameplay FPS. Collision disabled. Fixed camera, no touch input, scratch terrain only."}
	_json=JSON.stringify(report)
	var path:="user://TerraForge_GPU_AB_%d.json"%int(Time.get_unix_time_from_system())
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_string(_json)
		file.close()
	_label.text="A/B tamamlandı | %d ölçüm | JSON kopyala"%_rows.size()
	_copy.disabled=false
	_running=false
	# One-shot per scene instance, avoid accumulating cameras/lights.
	print("TF_CONTROLLED_AB_OK rows=",_rows.size()," restored_exact=true path=",path)
	if _ci:
		get_tree().quit(0)
