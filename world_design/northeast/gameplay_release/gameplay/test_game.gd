extends SceneTree
func _initialize():call_deferred("run")
func run():
	var world=load("res://gameplay/Survival.tscn").instantiate();root.add_child(world)
	for i in range(30):await physics_frame
	assert(world.tree_count==400 and world.rock_count==932)
	assert(world.player.is_on_floor())
	var ui=world.player.touch
	var ev=InputEventScreenTouch.new();ev.index=0;ev.position=Vector2(ui.size.x*.15,ui.size.y*.75);ev.pressed=true;ui._input(ev)
	var drag=InputEventScreenDrag.new();drag.index=0;drag.position=ev.position+Vector2(0,-100);ui._input(drag)
	assert(ui.stick.y<-.5)
	ev.pressed=false;ui._input(ev);assert(ui.stick==Vector2.ZERO)
	world.player.move_speed=5.0;world.player.run_speed=10.0 # deliberate physics stress speed
	var p=world.player.global_position
	world.player.touch.stick=Vector2(0,-1)
	for i in range(90):await physics_frame
	world.player.touch.stick=Vector2.ZERO
	for i in range(30):await physics_frame
	assert(world.player.global_position.distance_to(p)>2.0)
	assert(world.player.is_on_floor())
	assert(world.player.cam.global_position.y>world.terrain.data.get_height(world.player.cam.global_position))
	assert(world.player.rig.get_bone_count()==49 and world.player.animation!=null)
	var t=world.get_tree().get_nodes_in_group("bite_target")[0]
	t.global_position=world.player.global_position-world.player.model.basis.z*.8
	t.global_position.y=world.terrain.data.get_height(t.global_position)+.20
	await physics_frame
	world.player.bite();assert(t.hp==25);world.player.bite();await process_frame
	assert(not is_instance_valid(t))
	print("GAME_TEST_PASS movement=",world.player.global_position.distance_to(p)," hits=",world.player.hits," grounded=",world.player.is_on_floor())
	if not DisplayServer.get_name()=="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("/mnt/data/Kuzeydogu_Oyun_FareGozu.png")
	quit()
