extends SceneTree
const WATCH=preload("res://gameplay/gpu_watch.gd")
func _initialize():call_deferred("run")
func run():
	var p:=CharacterBody3D.new();root.add_child(p)
	p.position=Vector3(1,2,3);p.velocity=Vector3(4,-5,6)
	var w=WATCH.new();root.add_child(w);w.start(p)
	w.frame_times.append_array(PackedFloat32Array([10.0,20.0,40.0]))
	w.sample("interval")
	w.finish_writer()
	for category in ["frames","render","systems","movement","errors"]:
		var path:String=w.report_dir.path_join("000001_"+category+".json")
		assert(FileAccess.file_exists(path))
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(path))
		assert(data.category==category and data.segment==1)
		if category=="movement":assert(data.data[1].data.position==[1.0,2.0,3.0])
		if category=="frames":assert(data.data[1].data.p95_ms==40.0)
	print("GPU_WATCH_PASS five independent JSON reports; headless counters are not device measurements")
	w.queue_free();p.queue_free();await process_frame;quit()
