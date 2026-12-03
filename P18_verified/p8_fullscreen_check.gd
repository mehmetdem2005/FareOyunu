extends SceneTree
const Main = preload("res://pbr_integrated_walk.tscn")
func _initialize() -> void:
	call_deferred("check")
func frames(n: int) -> void:
	for i in range(n): await process_frame
func visible_prims() -> int:
	return RenderingServer.viewport_get_render_info(root.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
func check() -> void:
	var s := Main.instantiate()
	root.add_child(s)
	await frames(6)
	s.native_active = true
	s.p_menu.hide()
	s.stick.hide()
	var good: bool = root.size == Vector2i(2134,955) and s.p8_baked_active
	for pose in [0,5,6]:
		s._o_pose(pose)
		s._set_bounds(false)
		await frames(5)
		var reference := root.get_texture().get_image()
		var baseline := visible_prims()
		s._set_bounds(true)
		await frames(5)
		var candidate := root.get_texture().get_image()
		var after := visible_prims()
		var equal := reference.get_data() == candidate.get_data()
		good = good and equal and baseline>0 and after>0 and after<=baseline
		print("P8_FULL ",JSON.stringify({"pose":pose,"size":[root.size.x,root.size.y],"pixel_exact":equal,"before":baseline,"after":after}))
	print("P8_FULL_READY ",good)
	quit(0 if good else 2)
