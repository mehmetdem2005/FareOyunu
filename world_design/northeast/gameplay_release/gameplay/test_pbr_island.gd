extends SceneTree
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(35):await physics_frame
	var mode=w.pbr_mode
	assert(mode.materials.size()>10)
	var n:int=0;var rocks:int=0
	w.player.touch.toggle_pbr()
	assert(not mode.enabled and w.terrain.material.get_shader_param("pbr_enabled")==false)
	for mat:Material in mode.materials:
		if mat is BaseMaterial3D:
			assert(not mat.normal_enabled and not mat.ao_enabled and mat.metallic_specular==0.0);n+=1
		elif mat is ShaderMaterial:
			assert(mat.get_shader_parameter("pbr_enabled")==false);rocks+=1
	assert(n>5 and rocks==6)
	w.player.touch.toggle_pbr()
	assert(mode.enabled and w.terrain.material.get_shader_param("pbr_enabled")==true)
	for mat:Material in mode.materials:
		if mat is BaseMaterial3D:
			for name in mode.materials[mat]:assert(mat.get(name)==mode.materials[mat][name])
		else:assert(mat.get_shader_parameter("pbr_enabled")==true)
	assert(w.tree_count==400 and w.rock_count==932 and w.camera.far==1850.0)
	print("PBR_ISLAND_PASS standard=",n," rocks=",rocks," terrain_switch=true")
	w.queue_free();await process_frame;quit()
