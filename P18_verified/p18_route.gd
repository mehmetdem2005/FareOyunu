extends SceneTree
const RouteBenchmark=preload("res://p16_route_benchmark.gd")
func _initialize() -> void: call_deferred("check")
func check() -> void:
	for i in range(9): await process_frame
	var result: Dictionary=await RouteBenchmark.run(current_scene,OS.get_environment("STOCK_ROUTE_QUICK")=="1")
	var f:=FileAccess.open("user://Terrain3D_P16_Route.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(result))
		f.close()
	print("P16_ROUTE_RESULT ",JSON.stringify(result))
	quit(0 if result.get("complete",false) else 2)
