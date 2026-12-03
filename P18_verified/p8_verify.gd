extends SceneTree

const SCENE = preload("res://pbr_integrated_walk.tscn")
enum Pass { VISIBLE, SHADOW }
var scene: Node3D

func _initialize() -> void:
	call_deferred("verify")

func frames(n: int) -> void:
	for i in range(n):
		await process_frame

func capture() -> Image:
	var out := root.get_texture().get_image()
	if out != null and not out.is_empty():
		out.convert(Image.FORMAT_RGB8)
	return out

func count_render(shadows: bool) -> int:
	return RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW if shadows else RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)

func activate(name: String) -> void:
	scene.terrain.mesh_size = 32 if name == "mesh32" else 48
	scene.terrain.mesh_lods = 5 if name == "mesh32" else 4
	scene._p_apply("bounds" if name == "bounds" else "integrated" if name == "integrated" else "k4")

func verify() -> void:
	root.title = "Terrain3D P8"
	scene = SCENE.instantiate()
	root.add_child(scene)
	await frames(12)
	if not is_instance_valid(scene.terrain) or not scene.k4_verified or not scene._build_bounds() or RenderingServer.get_current_rendering_method() != "mobile":
		push_error("P8: runtime guards failed")
		quit(2)
		return
	scene.native_active = true
	var sun: DirectionalLight3D = scene.get_node("Sun")
	print("P8_SCENE ", JSON.stringify({"regions":scene.terrain.data.get_region_count(),"panel":scene.p_menu.visible,"shadow_enabled":sun.shadow_enabled,"shadow_prims":count_render(true),"godot":Engine.get_version_info().string,"gpu":RenderingServer.get_video_adapter_name(),"viewport":[root.size.x,root.size.y]}))
	scene.p_menu.hide()
	scene.stick.hide()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for pose in [0, 1, 2, 3, 4, 5, 6]:
		scene._o_pose(pose)
		activate("k4")
		await frames(9)
		var ref := capture()
		if ref == null or ref.is_empty() or count_render(false) <= 0:
			push_error("P8: not rendering")
			quit(2)
			return
		var base := count_render(false)
		for option in ["bounds", "mesh32", "integrated"]:
			activate(option)
			await frames(8)
			var candidate := capture()
			if candidate == null or candidate.is_empty():
				quit(2)
				return
			var diff: Dictionary = scene._diff(ref,candidate)
			print("P8_AB ",JSON.stringify({"pose":pose,"candidate":option,"max_delta":diff.get("max_delta",-1),"changed":diff.get("changed_channels",-1),"base_prims":base,"candidate_prims":count_render(false),"native":scene.terrain.get_meta("stock_native_stats",{})}))
	activate("k4")
	scene.native_active = false
	scene.p_menu.show()
	scene.stick.show()
	scene._spawn()
	await frames(12)
	print("P8_READY")
	quit()
