extends "res://pbr_exact_walk.gd"

const L1Static=preload("res://pbr_lighting_l1_static.gdshader")
const L1Atlas=preload("res://pbr_lighting_l1_atlas.gdshader")
const L2Static=preload("res://pbr_lighting_l2_static.gdshader")
const L2Atlas=preload("res://pbr_lighting_l2_atlas.gdshader")
const L_MARKER="res://grass_ground/pbr_exact/lighting_verified.json"

func _ready() -> void:
	super._ready()
	if OS.get_environment("STOCK_L1_CI")=="1":
		_run_lighting_probe.call_deferred()

func _l_shader(id: String, atlas: bool) -> Shader:
	if id=="l1":
		return L1Atlas if atlas else L1Static
	return L2Atlas if atlas else L2Static

func _l_gpu_sample(rid: RID) -> Dictionary:
	for i in range(8):
		await RenderingServer.frame_post_draw
	var gpu: Array[float]=[]
	for i in range(12):
		await RenderingServer.frame_post_draw
		var t:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(t) and t>0.0:
			gpu.append(t)
	return _k5_stats(gpu)

func _run_lighting_probe() -> void:
	if not k4_verified or not _build_surface() or not _build_atlas():
		push_error("STOCK_GRASS_FAIL L resource guard")
		get_tree().quit(1)
		return
	native_active=true
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	var sun: DirectionalLight3D=$Sun
	var saved_rotation:=sun.rotation_degrees
	var saved_energy:=sun.light_energy
	var saved_color:=sun.light_color
	var env: Environment=$Environment.environment
	var saved_ambient:=env.ambient_light_energy
	var saved_cap:=Engine.max_fps
	var saved_vsync:=DisplayServer.window_get_vsync_mode()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var rid:=get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	static_enabled=true
	surface_enabled=true
	slim_enabled=true
	albedo_only=false
	exact_enabled=true
	exact_variant="k4"
	var accepted: Dictionary={"l1":true,"l2":true}
	var counts: Dictionary={"l1":0,"l2":0}
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5)]
	var profiles: Array[Dictionary]=[
		{"rot":saved_rotation,"energy":saved_energy,"color":saved_color,"ambient":saved_ambient},
		{"rot":Vector3(-12,-70,0),"energy":1.4,"color":Color(1.0,.76,.52),"ambient":.35},
		{"rot":Vector3(-75,20,0),"energy":.4,"color":Color(.7,.85,1.0),"ambient":1.0}
	]
	for atlas in [false,true]:
		atlas_enabled=atlas
		for light_index in range(profiles.size()):
			var p: Dictionary=profiles[light_index]
			sun.rotation_degrees=p.rot
			sun.light_energy=p.energy
			sun.light_color=p.color
			env.ambient_light_energy=p.ambient
			for pose_index in range(poses.size()):
				var pose: Vector3=poses[pose_index]
				_pose(pose.x,pose.y,pose.z)
				exact_probe=null
				_apply_material()
				await _settle()
				var reference:=await _image()
				var timing_case: bool=not atlas and light_index==0 and pose_index==0
				if timing_case:
					print("STOCK_L_GPU ",JSON.stringify({"mode":"k4","gpu":await _l_gpu_sample(rid),"ci_software":true}))
				for id in ["l1","l2"]:
					exact_probe=_l_shader(id,atlas)
					_apply_material()
					await _settle()
					var candidate:=await _image()
					var diff:=_diff(reference,candidate)
					diff["mode"]=id
					diff["atlas"]=atlas
					diff["light"]=light_index
					diff["pose"]=pose_index
					diff["applied"]=exact_applied
					print("STOCK_L_VISUAL ",JSON.stringify(diff))
					counts[id]=int(counts[id])+1
					accepted[id]=bool(accepted[id]) and exact_applied and int(diff.get("max_delta",999))<=1
					if timing_case:
						print("STOCK_L_GPU ",JSON.stringify({"mode":id,"gpu":await _l_gpu_sample(rid),"ci_software":true}))
	exact_probe=null
	_apply_material()
	sun.rotation_degrees=saved_rotation
	sun.light_energy=saved_energy
	sun.light_color=saved_color
	env.ambient_light_energy=saved_ambient
	RenderingServer.viewport_set_measure_render_time(rid,false)
	Engine.max_fps=saved_cap
	DisplayServer.window_set_vsync_mode(saved_vsync)
	var manifest: Dictionary={}
	for id in ["l1","l2"]:
		if accepted[id] and int(counts[id])==12:
			manifest[id]={"static":_l_shader(id,false).code.sha256_text(),"atlas":_l_shader(id,true).code.sha256_text(),"max_allowed_delta":1}
	var f:=FileAccess.open(L_MARKER,FileAccess.WRITE)
	if f==null:
		push_error("STOCK_GRASS_FAIL L marker")
		get_tree().quit(1)
		return
	f.store_string(JSON.stringify(manifest))
	f.close()
	print("STOCK_L_DECISION ",JSON.stringify({"accepted":accepted,"counts":counts,"verified":manifest.keys()}))
	print("STOCK_L_READY")
	get_tree().quit(0)
