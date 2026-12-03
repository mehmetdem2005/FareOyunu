extends SceneTree
func _initialize() -> void: call_deferred("check")
func frames(n: int) -> void:
	for i in range(n): await process_frame
func check() -> void:
	await frames(8)
	var s:=current_scene
	s.native_active=true
	s.view_budget.set_occlusion_enabled(false)
	s.p_menu.hide()
	s.stick.hide()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for pose in [0,5,6]:
		s._o_pose(pose)
		var ref: PackedByteArray
		for mode in [48,40,56,64,0]:
			s.terrain.mesh_size=48 if mode==0 else mode
			s.exact_variant="k4" if mode==0 else "k3"
			s._apply_material()
			await frames(7)
			var image:=root.get_texture().get_image().get_data()
			if mode==48: ref=image
			var vp:=root.get_viewport_rid()
			var tris:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
			var draws:=RenderingServer.viewport_get_render_info(vp,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			print("P18_GEOM ",JSON.stringify({"pose":pose,"mode":"k4" if mode==0 else str(mode),"exact":image==ref,"tris":tris,"draws":draws}))
	print("P18_GEOM_DONE")
	quit()
