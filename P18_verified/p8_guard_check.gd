extends SceneTree
const Guard = preload("res://p8_control_guard.gd")

func _initialize() -> void:
	var correct := true
	var regions: Array[Terrain3DRegion] = []
	for z in range(4):
		for x in range(4):
			regions.append(load("res://valley_data/terrain3d_%02d_%02d.res" % [x,z]))
	var scan: Array[int] = []
	var hashes: Array[int] = []
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Guard.MAP))
	for iteration in range(5):
		var begin := Time.get_ticks_usec()
		for r in regions: correct = Guard.no_holes(r.control_map) and correct
		scan.append(Time.get_ticks_usec() - begin)
		begin = Time.get_ticks_usec()
		for i in range(regions.size()):
			var p := "%d,%d" % [i % 4, i / 4]
			correct = Guard.digest(regions[i].control_map.get_data()) == expected[p] and correct
		hashes.append(Time.get_ticks_usec() - begin)
	var changed := regions[0].control_map.get_data()
	changed[0] |= 4
	var modified := Image.create_from_data(512,512,false,Image.FORMAT_RF,changed)
	correct = correct and not Guard.no_holes(modified) and Guard.digest(changed) != expected["0,0"]
	scan.sort()
	hashes.sort()
	print("P8_GUARD_TEST ",JSON.stringify({"ok":correct,"scan_median_us":scan[2],"hash_median_us":hashes[2],"scope":"control map guard only"}))
	quit(0 if correct else 2)
