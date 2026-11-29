extends SceneTree
# Actual Terrain3D spatial shader / mesh rendering, same camera and
# authoritative RF maps. CI software GL; no frame-rate claims.
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed=true
		push_error("TF_TILE_TEXTURED_FAIL: "+message)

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

# Deterministic, nonuniform albedo and normal/roughness images.
# Real Terrain3DTextureAsset path, not a replacement shader.
func _make_asset(id: int) -> Resource:
	var albedo := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	var normal := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var checker := float((floori(float(x)/8.0)+floori(float(y)/8.0))%2)
			var color := Color(0.22+checker*0.35,0.48-checker*0.19,0.12+float(id)*0.26,0.8)
			albedo.set_pixel(x,y,color)
			normal.set_pixel(x,y,Color(0.5+0.08*sin(float(x)*0.2),0.5+0.08*cos(float(y)*0.2),0.98,0.55))
	albedo.generate_mipmaps()
	normal.generate_mipmaps()
	var asset := ClassDB.instantiate("Terrain3DTextureAsset") as Resource
	if asset==null:
		return null
	asset.call("set_id",id)
	asset.call("set_albedo_texture",ImageTexture.create_from_image(albedo))
	asset.call("set_normal_texture",ImageTexture.create_from_image(normal))
	return asset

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
	var assets: Object=terrain.get("assets")
	var asset0:=_make_asset(0)
	var asset1:=_make_asset(1)
	if assets==null or asset0==null or asset1==null:
		_check(false,"texture asset initialization")
		quit(1)
		return
	assets.call("set_texture_asset",0,asset0)
	assets.call("set_texture_asset",1,asset1)
	_check(int(assets.call("get_texture_count"))==2,"two actual texture assets")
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
		material.call("set_shader_param","auto_base_texture",0)
		material.call("set_shader_param","auto_overlay_texture",1)
		material.call("set_shader_param","macro_variation_enabled",false)
		data.call("update_maps",3,true,false)
		var untextured: Image
		if path.ends_with("world_surface.gdshader"):
			# World surface always overrides the generic array shading with
			# its own four material samplers. Test the production contract.
			var solid:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
			solid.fill(Color(0.95,0.08,0.70,1.0))
			solid.generate_mipmaps()
			var flat_tex:=ImageTexture.create_from_image(solid)
			for kind in ["soil","rock","sand","grass"]:
				material.call("set_shader_param",kind+"_tex",flat_tex)
			untextured=await _capture()
			for kind in ["soil","rock","sand","grass"]:
				var source:=load("res://world/"+kind+"_mips.res") as Image
				if source==null or source.is_empty() or not source.has_mipmaps():
					_check(false,"missing production texture "+kind)
					quit(1)
					return
				material.call("set_shader_param",kind+"_tex",ImageTexture.create_from_image(source))
		else:
			untextured=await _capture()
			material.call("set_shader_param","textures_enabled",true)
		var before:=await _capture()
		var texture_effect:=_diff(untextured,before)
		_check(int(texture_effect["pixels"])>100,"texture branch must visibly affect render "+path+" "+str(texture_effect))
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
		print("TF_TILE_TEXTURED_CASE shader=",path.get_file()," texture_effect_pixels=",texture_effect["pixels"]," baseline_diff=",baseline["pixels"]," tiled_diff=",parity["pixels"]," edited_diff=",edited_parity["pixels"]," restored_diff=",undo_parity["pixels"]," visible_edit_pixels=",visible["pixels"])
	stage.free()
	if not failed:
		print("TF_TILE_TEXTURED_OK shaders=2 exact=true")
	quit(1 if failed else 0)
