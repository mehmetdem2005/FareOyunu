extends SceneTree
# Actual Terrain3D spatial shader / mesh rendering, same camera and
# authoritative RF maps. CI software GL; no frame-rate claims.
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed=true
		push_error("TF_TILE_VISUAL_FAIL: "+message)

func _capture() -> Image:
	for frame in range(5):
		await process_frame
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img!=null:
		img.convert(Image.FORMAT_RGBA8)
	return img

func _diff(a: Image,b: Image) -> Dictionary:
	if a==null or b==null or a.get_size()!=b.get_size():
		return {"pixels":-1,"max_delta":255}
	var aa:=a.get_data()
	var bb:=b.get_data()
	var count:=0
	var max_delta:=0
	for i in range(0,aa.size(),4):
		var delta:=0
		for k in range(3):
			delta=maxi(delta,absi(int(aa[i+k])-int(bb[i+k])))
		if delta>0:
			count+=1
		max_delta=maxi(max_delta,delta)
	return {"pixels":count,"max_delta":max_delta}

func _run() -> void:
	root.size=Vector2i(640,480)
	var stage:=Node3D.new()
	root.add_child(stage)
	var camera:=Camera3D.new()
	stage.add_child(camera)
	camera.position=Vector3(128,80,121)
	camera.look_at(Vector3(128,0,62))
	camera.current=true
	camera.far=400.0
	var sun:=DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-55,-35,0)
	sun.light_energy=1.0
	sun.shadow_enabled=false
	var env_node:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0.12,0.02,0.20)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color.WHITE
	env.ambient_light_energy=0.65
	env_node.environment=env
	stage.add_child(env_node)
	var terrain:=ClassDB.instantiate("Terrain3D") as Node3D
	var material:=ClassDB.instantiate("Terrain3DMaterial") as Resource
	if terrain==null or material==null:
		_check(false,"native terrain missing")
		quit(1)
		return
	material.set("max_regions",64)
	material.set("world_background",0)
	material.set("shader_override",load("res://shaders/world_surface.gdshader"))
	material.set("shader_override_enabled",true)
	terrain.set("material",material)
	terrain.set("vertex_spacing",0.25)
	terrain.set("mesh_size",16)
	terrain.set("mesh_lods",7)
	terrain.set("tessellation_level",0)
	terrain.set("collision_mode",0)
	stage.add_child(terrain)
	terrain.call("set_camera",camera)
	if int(terrain.call("get_region_size"))!=512:
		terrain.call("change_region_size",512)
	var data: Object=terrain.get("data")
	if data==null or int(terrain.call("get_region_size"))!=512:
		_check(false,"native data initialization")
		quit(1)
		return
	for x in range(2):
		var reg: Resource=data.call("add_region_blank",Vector2i(x,0),false)
		if reg==null:
			_check(false,"region creation")
			quit(1)
			return
	data.call("update_maps",3,true,false)
	material.call("set_show_checkered",false)
	# Non-flat fixture spans an internal tile intersection and region seam.
	for center in [Vector2(64,64),Vector2(128,64),Vector2(192,64)]:
		var plan: Dictionary=data.call("tf_plan_brush",center,0,12.0,5.0,0.0)
		var write: Dictionary=data.call("tf_write_brush",plan["changes"])
		_check(str(write.get("error","invalid")).is_empty() and not write["actual"].is_empty(),"fixture sculpt")
	for path in ["res://shaders/world_surface.gdshader","res://shaders/terrain3d_lightweight.gdshader"]:
		# Change shader only in legacy mode; lifecycle transitions during
		# active tiled mode are a separate gate.
		material.set("shader_override",load(path))
		material.call("set_shader_param","textures_enabled",false)
		data.call("update_maps",3,true,false)
		var before:=await _capture()
		var stable:=await _capture()
		var baseline:=_diff(before,stable)
		_check(int(baseline["pixels"])==0,"legacy render must be stable "+path)
		_check(before!=null and before.get_width()>=320 and before.get_height()>=240,"valid render size")
		_check(bool(data.call("tf_set_height_tiled",true)),"activate tiles "+path)
		var tiled:=await _capture()
		var parity:=_diff(before,tiled)
		_check(int(parity["pixels"])==0,"legacy/tiled pixel parity "+path+" "+str(parity))
		# Actual brush must visibly change the frame; avoids an empty-scene
		# false positive. Apply at center of camera target across seam.
		var edit_plan: Dictionary=data.call("tf_plan_brush",Vector2(128,62),0,10.0,6.0,0.0)
		var edit: Dictionary=data.call("tf_write_brush",edit_plan["changes"],true,true,true,true,true)
		_check(str(edit.get("error","invalid")).is_empty() and bool(edit.get("profile",{}).get("height_tiled",false)),"tiled sculpt")
		var edited_tiled:=await _capture()
		var visible:=_diff(tiled,edited_tiled)
		_check(int(visible["pixels"])>100,"nontrivial visible sculpt "+path+" "+str(visible))
		_check(bool(data.call("tf_set_height_tiled",false)),"disable tiles")
		var edited_legacy:=await _capture()
		var edited_parity:=_diff(edited_tiled,edited_legacy)
		_check(int(edited_parity["pixels"])==0,"edited render parity "+path+" "+str(edited_parity))
		var undo: Dictionary=data.call("tf_write_brush",edit_plan["originals"])
		_check(str(undo.get("error","invalid")).is_empty(),"restore sculpt")
		var restored:=await _capture()
		var undo_parity:=_diff(before,restored)
		_check(int(undo_parity["pixels"])==0,"restored render parity "+path+" "+str(undo_parity))
		print("TF_TILE_VISUAL_CASE shader=",path.get_file()," baseline_diff=",baseline["pixels"]," tiled_diff=",parity["pixels"]," edited_diff=",edited_parity["pixels"]," restored_diff=",undo_parity["pixels"]," visible_edit_pixels=",visible["pixels"])
	stage.free()
	if not failed:
		print("TF_TILE_VISUAL_OK shaders=2 exact=true")
	quit(1 if failed else 0)
