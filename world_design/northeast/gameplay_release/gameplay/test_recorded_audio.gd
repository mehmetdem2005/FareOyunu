extends SceneTree
func _initialize():call_deferred("run")
func run():
	var world=load("res://gameplay/Survival.tscn").instantiate();root.add_child(world)
	for i in range(30):await physics_frame
	var p=world.player
	var counts={}
	for surface in ["grass","dirt","gravel","stone","sand"]:
		assert(p.surface_audio.has(surface))
		var bank:Array=p.surface_audio[surface];assert(not bank.is_empty());counts[surface]=bank.size()
		for s in bank:assert(s is AudioStreamWAV and s.get_length()>0)
	for a in [world.nature_wind,world.nature_birds,world.music]:
		assert(a.stream is AudioStreamOggVorbis and a.stream.get_length()>60 and a.stream.loop and a.playing)
	assert(p.audio_bite.stream is AudioStreamWAV and p.audio_bite.stream.get_length()>0)
	p.touch.stick=Vector2(0,-1)
	for i in range(90):await physics_frame
	assert(not p.last_surface.is_empty() and p.audio_step.stream is AudioStreamWAV)
	assert(p.previous_step.has(p.last_surface))
	p.touch.stick=Vector2.ZERO
	print("REAL_AUDIO_PASS banks=",counts," surface=",p.last_surface," nature=",world.nature_wind.stream.get_length()," music=",world.music.stream.get_length())
	quit()
