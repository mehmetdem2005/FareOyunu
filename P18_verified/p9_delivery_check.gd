extends SceneTree

const Main = preload("res://pbr_integrated_walk.tscn")
const Guard = preload("res://p8_control_guard.gd")

func _initialize() -> void:
	call_deferred("verify")

func frames(n: int) -> void:
	for i in range(n): await process_frame

func capture() -> String:
	var im := root.get_texture().get_image()
	return Guard.digest(im.get_data()) if im != null and not im.is_empty() else ""

func verify() -> void:
	var scene := Main.instantiate()
	var start := Time.get_ticks_usec()
	root.add_child(scene)
	var start_us := Time.get_ticks_usec() - start
	await frames(12)
	var eager := OS.get_environment("STOCK_P9_EAGER_ARM") == "1"
	var arm_on_boot := is_instance_valid(scene.grass_arm)
	var panel: bool = scene.p_menu.is_visible_in_tree()
	var good: bool = eager == arm_on_boot and scene.exact_applied and scene.p8_baked_active and panel
	scene.native_active = true
	scene.p_menu.hide()
	scene.stick.hide()
	scene._o_pose(5)
	await frames(9)
	var startup := capture()
	scene._p_apply("original")
	await frames(9)
	var original := capture()
	var binding: Dictionary = scene._p_binding("original")
	var arm_bytes: int = scene.grass_arm.get_image().get_data().size() if is_instance_valid(scene.grass_arm) else 0
	good = good and not startup.is_empty() and not original.is_empty() and binding.ok and arm_bytes == 4194303
	scene._p_apply("k4")
	scene._set_bounds(true)
	await frames(9)
	var restored := capture()
	good = good and not restored.is_empty() and scene.exact_applied and scene.bounds_enabled
	print("P9_DELIVERY ",JSON.stringify({"pass":good,"eager":eager,"arm_at_boot":arm_on_boot,
		"launch_us":start_us,"boot":startup,"original":original,"restored":restored,
		"lazy_saved_source_bytes":arm_bytes,"viewport":[root.size.x,root.size.y],"panel":panel,"fallback_binding_ok":binding.ok,"exact_restored":scene.exact_applied,"p8_bounds_restored":scene.bounds_enabled}))
	quit(0 if good else 2)
