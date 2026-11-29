extends SceneTree
const Brush = preload("res://addons/terraforge_native/native_brush.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("NATIVE_BRUSH_SMOKE_FAIL: "+message)

func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.position = Vector3(128,30,64)
	camera.current = true
	var terrain := ClassDB.instantiate("Terrain3D") as Node3D
	var material := ClassDB.instantiate("Terrain3DMaterial") as Resource
	if terrain == null or material == null:
		push_error("NATIVE_BRUSH_SMOKE_FAIL: native class unavailable")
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
	var data: Object = terrain.get("data")
	if data == null or int(terrain.call("get_region_size"))!=512:
		push_error("NATIVE_BRUSH_SMOKE_FAIL: initialization")
		quit(1)
		return
	for x in range(2):
		var region: Resource = data.call("add_region_blank",Vector2i(x,0),false)
		if region==null:
			push_error("NATIVE_BRUSH_SMOKE_FAIL: blank region")
			quit(1)
			return
	data.call("update_maps",3,true,false)
	material.call("set_show_checkered",false)
	await process_frame
	var region0: Resource = data.call("get_region",Vector2i.ZERO)
	var source_h: Image = region0.call("get_height_map")
	var source_c: Image = region0.call("get_control_map")
	check(source_h.get_format()==Image.FORMAT_RF and source_c.get_format()==Image.FORMAT_RF,"CPU RF survives upload")
	var initial_control := source_c.get_data()
	var brush := Brush.new()
	brush.attach(terrain)
	# Match the user brush radius/power on the interior of one region.
	var inside := Vector3(64,0,64)
	brush.begin()
	var interior_error := brush.dab(inside,0,8.0,3.0)
	brush.end()
	check(interior_error.is_empty() and brush.last_changed_cells>0 and absf(float(data.call("get_height",inside))-3.0)<0.00001,"8m interior raise: "+interior_error)
	check(brush.undo()=="Native undo applied." and is_zero_approx(float(data.call("get_height",inside))),"8m interior undo")
	var center := Vector3(128,0,64)
	var left := Vector3(127.75,0,64)
	var hit: Vector3 = terrain.call("get_intersection",center+Vector3.UP*20.0,Vector3.DOWN,false)
	check(hit.is_finite() and hit.distance_to(center)<0.01,"native flat surface intersection")
	check(is_zero_approx(float(data.call("get_height",center))),"initial center")
	brush.begin()
	var error := brush.dab(hit,0,2.0,3.0)
	check(error.is_empty() and brush.last_changed_cells>0,"raise accepted: "+error)
	brush.end()
	var raised := float(data.call("get_height",center))
	check(absf(raised-3.0)<0.00001,"center raise")
	check(float(data.call("get_height",left))>0.0,"cross-region raise")
	check(brush.undo()=="Native undo applied.","undo")
	check(is_zero_approx(float(data.call("get_height",center))) and is_zero_approx(float(data.call("get_height",left))),"undo values")
	check(brush.redo()=="Native redo applied.","redo")
	check(absf(float(data.call("get_height",center))-raised)<0.00001,"redo value")
	brush.begin()
	error=brush.dab(center,1,2.0,1.0)
	brush.end()
	check(error.is_empty() and absf(float(data.call("get_height",center))-2.0)<0.00001,"lower")
	var final_h: Image = region0.call("get_height_map")
	var final_c: Image = region0.call("get_control_map")
	check(final_h.get_format()==Image.FORMAT_RF and final_c.get_format()==Image.FORMAT_RF,"CPU RF survives incremental update")
	check(final_c.get_data()==initial_control,"control word bytes unchanged")
	# Linux CI readback only. No GPU readback in normal editing.
	var layer := int(data.call("get_region_id",Vector2i.ZERO))
	var gpu_h := RenderingServer.texture_2d_layer_get(data.call("get_height_maps_rid"),layer)
	var gpu_c := RenderingServer.texture_2d_layer_get(data.call("get_control_maps_rid"),layer)
	check(gpu_h!=null and gpu_h.get_format()==Image.FORMAT_RGBA8 and gpu_h.get_data()==final_h.get_data(),"GPU height RGBA8 exact bytes after update")
	check(gpu_c!=null and gpu_c.get_format()==Image.FORMAT_RGBA8 and gpu_c.get_data()==final_c.get_data(),"GPU control RGBA8 exact bytes")
	# R2b4a: actual native terrain and brush, explicit live opt-in. The
	# authoritative map and texture array must match after every transaction.
	check(bool(data.call("tf_set_height_tiled",true)) and bool(data.call("tf_height_is_tiled")),"live tile activate")
	await process_frame
	check(bool(material.call("get_shader_param","_tf_height_tiled")),"live tile material flag")
	# Internal checkered toggles recompile the injected code, not the raw
	# override. They must not disable a valid tiled layout.
	material.call("set_show_checkered",false)
	material.call("set_show_checkered",true)
	await process_frame
	check(bool(data.call("tf_height_is_tiled")) and bool(material.call("get_shader_param","_tf_height_tiled")),"internal shader reinjection retains tile layout")
	_check_tile_maps(data)
	print("TF_TILE_INTERNAL_REINJECT_OK")
	var tile_cases := [Vector3(48,0,48),Vector3(64,0,64),Vector3(128,0,48)]
	for tile_case in range(tile_cases.size()):
		var pt: Vector3=tile_cases[tile_case]
		var plan: Dictionary=data.call("tf_plan_brush",Vector2(pt.x,pt.z),0,2.0,1.0,0.0)
		var change: Dictionary=data.call("tf_write_brush",plan["changes"],true,true,true,true,true)
		var profile: Dictionary=change.get("profile",{})
		var expected: int=[1,4,2][tile_case]
		check(str(change["error"]).is_empty() and change["actual"]==plan["changes"],"live tile write")
		check(bool(profile.get("height_tiled",false)) and int(profile.get("uploaded_layers",0))==expected and int(profile.get("layer_bytes_est",0))==expected*262144,"live tile upload count")
		_check_tile_maps(data)
		var undo: Dictionary=data.call("tf_write_brush",plan["originals"])
		check(str(undo["error"]).is_empty() and undo["actual"]==plan["originals"],"live tile restore")
		_check_tile_maps(data)
		print("TF_LIVE_TILE_OK case=",tile_case," layers=",profile.get("uploaded_layers")," bytes=",profile.get("layer_bytes_est")," publish_us=",profile.get("publish_cpu_us"))
	# Generic update without masks must upload all tiles. Rebuild retains
	# requested layout and synchronizes the shader to actual layout.
	data.call("update_maps",0,true,false)
	await process_frame
	check(bool(data.call("tf_height_is_tiled")) and bool(material.call("get_shader_param","_tf_height_tiled")),"live tile rebuild")
	_check_tile_maps(data)
	check(bool(data.call("tf_set_height_tiled",false)) and not bool(data.call("tf_height_is_tiled")),"live tile disable")
	await process_frame
	check(not bool(material.call("get_shader_param","_tf_height_tiled")),"live tile legacy flag")
	var restored_gpu := RenderingServer.texture_2d_layer_get(data.call("get_height_maps_rid"),layer)
	check(restored_gpu!=null and restored_gpu.get_data()==final_h.get_data(),"live tile legacy readback")
	# R2b4c: keep current layer IDs correct across bulk topology edits.
	check(bool(data.call("tf_set_height_tiled",true)),"lifecycle enable")
	var new_region: Resource=data.call("add_region_blank",Vector2i(-1,0),false)
	check(new_region!=null,"lifecycle bulk add")
	data.call("update_maps",3,false,false)
	await process_frame
	check(bool(data.call("tf_height_is_tiled")) and int(data.call("get_region_count"))==3,"lifecycle bulk add layout")
	_check_tile_maps(data)
	var added_plan: Dictionary=data.call("tf_plan_brush",Vector2(-32,48),0,2.0,1.0,0.0)
	var added_write: Dictionary=data.call("tf_write_brush",added_plan["changes"])
	check(str(added_write.get("error","invalid")).is_empty() and not added_write["actual"].is_empty(),"new region edit")
	_check_tile_maps(data)
	# Remove an earlier layer so another region is remapped.
	var original_first: Resource=data.call("get_region",Vector2i.ZERO)
	data.call("remove_regionl",Vector2i.ZERO,false)
	data.call("update_maps",3,false,false)
	await process_frame
	check(bool(data.call("tf_height_is_tiled")) and int(data.call("get_region_count"))==2,"lifecycle bulk remove layout")
	_check_tile_maps(data)
	check(int(data.call("add_region",original_first,false))==OK,"restore removed original")
	data.call("remove_regionl",Vector2i(-1,0),false)
	data.call("update_maps",3,false,false)
	await process_frame
	_check_tile_maps(data)
	print("TF_TILE_TOPOLOGY_OK")
	# Swapping to the other compatible shader must disable tile mode and
	# bind the rebuilt whole-region texture. No implicit reactivation.
	material.set("shader_override",load("res://shaders/terrain3d_lightweight.gdshader"))
	await process_frame
	check(not bool(data.call("tf_height_is_tiled")) and not bool(material.call("get_shader_param","_tf_height_tiled")),"shader transition opt-out")
	var legacy_layer := int(data.call("get_region_id",Vector2i.ZERO))
	var legacy_gpu := RenderingServer.texture_2d_layer_get(data.call("get_height_maps_rid"),legacy_layer)
	check(legacy_gpu!=null and legacy_gpu.get_data()==final_h.get_data(),"shader transition legacy GPU bytes")
	material.set("shader_override",load("res://shaders/world_surface.gdshader"))
	data.call("update_maps",3,true,false)
	await process_frame
	check(not bool(data.call("tf_height_is_tiled")),"no implicit reactivation")
	check(bool(data.call("tf_set_height_tiled",true)),"explicit reactivation")
	_check_tile_maps(data)
	check(bool(data.call("tf_set_height_tiled",false)),"final legacy switch")
	print("TF_TILE_SHADER_TRANSITION_OK")
	if failures==0:
		print("TF_LIVE_TILE_SWITCH_OK exact=true")
		print("TERRAFORGE_PACKED_RF_OK cpu_rf=true gpu_bytes_exact=true")
		print("NATIVE_BRUSH_SMOKE_OK regions=2 raise_lower_undo_redo=true")
	stage.free()
	quit(0 if failures==0 else 1)

func _check_tile_maps(data: Object) -> void:
	for region_loc: Vector2i in data.call("get_region_locations"):
		var reg: Resource=data.call("get_region",region_loc)
		var source: Image=reg.call("get_height_map")
		var region_id := int(data.call("get_region_id",region_loc))
		for slot in range(4):
			var expected := source.get_region(Rect2i(Vector2i(slot%2,floori(float(slot)/2.0))*256,Vector2i(256,256)))
			var actual := RenderingServer.texture_2d_layer_get(data.call("get_height_maps_rid"),region_id*4+slot)
			check(actual!=null and actual.get_format()==Image.FORMAT_RGBA8 and actual.get_data()==expected.get_data(),"live tile GPU exact")
