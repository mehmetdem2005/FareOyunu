extends SceneTree
const Budget=preload("res://addons/terrain_3d/src/mobile_view_budget.gd")
func _initialize() -> void: call_deferred("bake")
func bake() -> void:
	await process_frame
	var s:=current_scene
	var t: Terrain3D=s.terrain
	var signature:=Budget.world_signature(t)
	var occ:=Budget.make_conservative_occluder(t,6)
	if signature.is_empty() or occ==null:
		print("P17_BAKE_FAIL")
		quit(2)
		return
	occ.set_meta("world_signature",signature)
	var code:=ResourceSaver.save(occ,"res://valley_data/p17_terrain_occ.res",ResourceSaver.FLAG_COMPRESS)
	print("P17_BAKE ",JSON.stringify({"code":code,"tris":occ.indices.size()/3,"signature":signature}))
	quit(0 if code==OK else 2)
