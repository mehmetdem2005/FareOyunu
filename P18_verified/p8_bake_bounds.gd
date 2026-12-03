extends SceneTree
const Guard = preload("res://p8_control_guard.gd")

func _initialize() -> void:
	var record := {}
	var ranges := PackedFloat32Array()
	ranges.resize(2048)
	for z in range(4):
		for x in range(4):
			var key := "%d,%d" % [x,z]
			var r := load("res://valley_data/terrain3d_%02d_%02d.res" % [x,z]) as Terrain3DRegion
			if r == null or r.height_map == null or r.height_map.get_format() != Image.FORMAT_RF or r.height_map.get_size() != Vector2i(512,512):
				quit(2)
				return
			var bytes := r.height_map.get_data()
			var values := bytes.to_float32_array()
			record[key] = Guard.digest(bytes)
			for bz in range(8):
				for bx in range(8):
					var low := INF
					var high := -INF
					for pz in range(bz * 64, (bz + 1) * 64):
						for px in range(bx * 64, (bx + 1) * 64):
							var h := values[pz * 512 + px]
							if not is_finite(h):
								quit(2)
								return
							low = minf(low, h)
							high = maxf(high, h)
					var i := ((z * 8 + bz) * 32 + x * 8 + bx) * 2
					ranges[i] = low
					ranges[i + 1] = high
	var file := FileAccess.open("res://valley_data/p8_height_bounds.json", FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify({"regions":record,"ranges":Array(ranges)}, "", true, true) + "\n")
	file.close()
	print("P8_BOUNDS_BAKE_OK")
	quit()
