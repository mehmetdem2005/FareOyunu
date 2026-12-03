extends SceneTree
func _initialize():call_deferred("run")
func run():
	var world=load("res://gameplay/Survival.tscn").instantiate();root.add_child(world)
	for i in range(12):await physics_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("/mnt/data/Kuzeydogu_Oyun_FareGozu.png")
	print("GAME_CAPTURE_OK")
	quit()
