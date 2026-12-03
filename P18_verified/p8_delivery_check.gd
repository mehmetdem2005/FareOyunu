extends SceneTree
const MainScene = preload("res://pbr_integrated_walk.tscn")
func _initialize() -> void:
	call_deferred("run")
func frames(count: int) -> void:
	for i in range(count): await process_frame
func run() -> void:
	var s := MainScene.instantiate()
	root.add_child(s)
	await frames(6)
	var actual: PackedFloat32Array = s.terrain.get_meta("mobile_tight_height_ranges",PackedFloat32Array())
	var stats: Dictionary = s.terrain.get_meta("stock_native_stats",{})
	var good: bool = s.p8_baked_active and stats.get("mode") == 7 and actual.size() == 2048 and s.p_menu.is_visible_in_tree()
	s.bounds_ready = false
	good = good and s._build_bounds() and actual == s.terrain.get_meta("mobile_tight_height_ranges")
	var start: Vector3 = s.camera.position
	var down := InputEventScreenTouch.new()
	down.index = 7
	down.pressed = true
	down.position = Vector2(105,root.size.y-105)
	s._input(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 7
	drag.position = down.position - Vector2(0,50)
	s._input(drag)
	await frames(12)
	good = good and s.camera.position.distance_to(start) > 0.01
	down.pressed = false
	s._input(down)
	s.terrain.data.height_maps_changed.emit()
	await frames(6)
	good = good and not s.p8_baked_active and not s.bounds_enabled and int(s.terrain.get_meta("stock_native_mode", -1)) == 3
	print("P8_DELIVERY ",good)
	quit(0 if good else 2)
