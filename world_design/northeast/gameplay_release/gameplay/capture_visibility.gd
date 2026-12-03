extends SceneTree
func _initialize():call_deferred("run")
func snap(path:String):
	for i in range(3):await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image();assert(not img.is_empty());assert(img.save_png(path)==OK)
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(65):await physics_frame
	await snap("/mnt/data/Kuzeydogu_V55_Bitki_FareGozu.png")
	var p=w.player;p.set_physics_process(false)
	var c:Camera3D=w.camera
	p.global_position=Vector3(1176,154,512)
	for i in range(12):await physics_frame
	w.refresh_lod()
	c.global_position=Vector3(1176,158,512);c.look_at(Vector3(620,70,850),Vector3.UP)
	c.far=200.0;await snap("/tmp/v55_far_old.png")
	c.far=1850.0;await snap("/mnt/data/Kuzeydogu_V55_Uzak_Arazi.png")
	c.look_at(Vector3(650,60,240),Vector3.UP);await snap("/tmp/v55_far_other.png")
	print("V55_CAPTURE_PASS 4 captures from actual Godot scene; software Compatibility renderer, not Android")
	w.queue_free();await process_frame;quit()
