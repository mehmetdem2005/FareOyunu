extends SceneTree
const Guard = preload("res://p8_control_guard.gd")

func _initialize() -> void:
	var record := {}
	for z in range(4):
		for x in range(4):
			var r := load("res://valley_data/terrain3d_%02d_%02d.res" % [x,z]) as Terrain3DRegion
			if r == null or not Guard.no_holes(r.control_map):
				push_error("P8 bake: invalid control region")
				quit(2)
				return
			record["%d,%d" % [x,z]] = Guard.digest(r.control_map.get_data())
	var f := FileAccess.open(Guard.MAP,FileAccess.WRITE)
	if f == null:
		quit(2)
		return
	f.store_string(JSON.stringify(record) + "\n")
	f.close()
	print("P8_BAKE_OK ",record.size())
	quit()
