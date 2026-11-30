extends SceneTree
const Setup=preload("res://addons/terrain_3d/src/mobile_size_setup.gd")
const MobileProfile=preload("res://addons/terrain_3d/src/mobile_shader_profile.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var t:=Terrain3D.new()
	root.add_child(t)
	var pick:=t.get_node_or_null("MouseViewport") as SubViewport
	if pick!=null:
		pick.render_target_update_mode=SubViewport.UPDATE_DISABLED
	await process_frame
	var result: Dictionary=Setup.create_grid(t,64,.25,2,3,"res://terrain_data/ci_grid")
	if not result.get("ok",false) or t.data.get_region_count()!=6 or t.region_size!=64 or not is_equal_approx(t.vertex_spacing,.25) or t.material.world_background!=Terrain3DMaterial.NONE:
		push_error("STOCK_SMOKE_FAIL "+str(result))
		quit(1)
		return
	if Setup.create_grid(t,128,.25,1,1,"res://terrain_data/ci_second").get("ok",false):
		push_error("STOCK_SMOKE_FAIL existing grid overwritten")
		quit(1)
		return
	var m: Dictionary=MobileProfile.apply(t)
	if not m.get("ok",false) or not t.material.shader_override_enabled or t.material.max_regions!=64:
		push_error("STOCK_SMOKE_FAIL mobile profile "+str(m))
		quit(1)
		return
	await process_frame
	await process_frame
	print("STOCK_MOBILE_GRID_OK ",m)
	print("STOCK_SIZE_OK ",result," regions=",t.data.get_region_count()," finite_background=true")
	quit()
