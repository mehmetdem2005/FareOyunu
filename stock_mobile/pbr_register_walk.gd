extends "res://pbr_exact_walk.gd"

const M1Static=preload("res://pbr_register_m1_static.gdshader")
const M1Atlas=preload("res://pbr_register_m1_atlas.gdshader")
const M2Static=preload("res://pbr_register_m2_static.gdshader")
const M2Atlas=preload("res://pbr_register_m2_atlas.gdshader")
const M3Static=preload("res://pbr_register_m3_static.gdshader")
const M3Atlas=preload("res://pbr_register_m3_atlas.gdshader")
const M_MARKER="res://grass_ground/pbr_exact/register_verified.json"

func _ready() -> void:
	super._ready()
	if OS.get_environment("STOCK_M1_CI")=="1":
		_run_register_probe.call_deferred()

func _m_shader(id: String, atlas: bool) -> Shader:
	if id=="m1":
		return M1Atlas if atlas else M1Static
	if id=="m2":
		return M2Atlas if atlas else M2Static
	return M3Atlas if atlas else M3Static

func _m_gpu_sample(rid: RID) -> Dictionary:
	for i in range(8):
		await RenderingServer.frame_post_draw
	var gpu: Array[float]=[]
	for i in range(12):
		await RenderingServer.frame_post_draw
		var t:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
		if is_finite(t) and t>0.0:
			gpu.append(t)
	return _k5_stats(gpu)

func _run_register_probe() -> void:
	if not k4_verified or not _build_surface() or not _build_atlas():
		push_error("STOCK_GRASS_FAIL M resource guard")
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
	var accepted: Dictionary={"m1":true,"m2":true,"m3":true}
	var counts: Dictionary={"m1":0,"m2":0,"m3":0}
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(280,55,PI)]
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
				if pose_index==2:
					camera.position.y=terrain.data.get_height(Vector3(pose.x,0,pose.y))+.25
					camera.rotation.x=-.65
				exact_probe=null
				_apply_material()
				await _settle()
				var reference:=await _image()

				for id in ["m1","m2","m3"]:
					exact_probe=_m_shader(id,atlas)
					_apply_material()
					await _settle()
					var candidate:=await _image()
					var diff:=_diff(reference,candidate)
					diff["mode"]=id
					diff["atlas"]=atlas
					diff["light"]=light_index
					diff["pose"]=pose_index
					diff["applied"]=exact_applied
					print("STOCK_M_VISUAL ",JSON.stringify(diff))
					counts[id]=int(counts[id])+1
					accepted[id]=bool(accepted[id]) and exact_applied and int(diff.get("max_delta",999))<=1
	# Separate repeat timing from image readback; reverse the order to bracket drift.
	atlas_enabled=false
	sun.rotation_degrees=saved_rotation
	sun.light_energy=saved_energy
	sun.light_color=saved_color
	env.ambient_light_energy=saved_ambient
	_pose(280,55,PI)
	for order in [["k4","m1","m2","m3"],["m3","m2","m1","k4"]]:
		for id in order:
			exact_probe=null if id=="k4" else _m_shader(id,false)
			_apply_material()
			await _settle()
			print("STOCK_M_GPU ",JSON.stringify({"mode":id,"gpu":await _m_gpu_sample(rid),"ci_software":true,"applied":exact_applied,"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}))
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
	for id in ["m1","m2","m3"]:
		if accepted[id] and int(counts[id])==18:
			manifest[id]={"static":_m_shader(id,false).code.sha256_text(),"atlas":_m_shader(id,true).code.sha256_text(),"max_allowed_delta":1}
	var f:=FileAccess.open(M_MARKER,FileAccess.WRITE)
	if f==null:
		push_error("STOCK_GRASS_FAIL M marker")
		get_tree().quit(1)
		return
	f.store_string(JSON.stringify(manifest))
	f.close()
	print("STOCK_M_DECISION ",JSON.stringify({"accepted":accepted,"counts":counts,"verified":manifest.keys()}))
	print("STOCK_M_READY")
	get_tree().quit(0)
