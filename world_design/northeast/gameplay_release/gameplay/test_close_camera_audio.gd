extends SceneTree
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(45):await physics_frame
	var p=w.player
	var aim:Vector3=p.global_position+p.model.position+p.model.basis.y*.34
	var dist:float=p.cam.global_position.distance_to(aim)
	var expected:Vector3=(aim-p.follow_basis.z*.16-p.cam.global_position).normalized()
	var error:float=rad_to_deg((-p.cam.global_basis.z).angle_to(expected))
	assert(dist>1.0 and dist<1.6 and error<.05 and p.cam.fov==62)
	var before:Vector3=-p.cam.global_basis.z
	p.touch.look_delta=Vector2(0,65)
	for i in range(35):await physics_frame
	var changed:float=rad_to_deg(before.angle_to(-p.cam.global_basis.z))
	assert(changed>7.0)
	assert(p.audio_step is AudioStreamPlayer and p.audio_bite is AudioStreamPlayer)
	assert(w.nature_wind.volume_db>7 and w.nature_birds.volume_db>16 and w.music.volume_db==-10)
	assert(AudioServer.get_bus_effect(0,AudioServer.get_bus_effect_count(0)-1) is AudioEffectHardLimiter)
	print("CLOSE_CAMERA_AUDIO_PASS distance=",dist," look_error_deg=",error," vertical_swipe_deg=",changed," wind_db=",w.nature_wind.volume_db," birds_db=",w.nature_birds.volume_db," music_db=",w.music.volume_db," gains=",p.surface_gain)
	w.queue_free();await process_frame;quit()
