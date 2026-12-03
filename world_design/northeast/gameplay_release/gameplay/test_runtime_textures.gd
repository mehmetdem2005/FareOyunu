extends SceneTree
const TEX=preload("res://gameplay/runtime_textures.gd")
func _initialize():call_deferred("run")
func run():
	assert(TEX.select_root()==TEX.RAW_ROOT)
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(40):await physics_frame
	var count:int=w.terrain.assets.get_texture_count();var resident:int=0
	for i in range(count):
		var a=w.terrain.assets.get_texture_asset(i)
		if a.albedo_texture!=null:resident+=1
		if a.normal_texture!=null:resident+=1
	print("SOURCE_TEXTURES count=",count," resident=",resident," free=",w.terrain.free_editor_textures)
	assert(w.terrain.free_editor_textures and count==0 and resident==0)
	assert(w.tree_count==400 and w.rock_count==932 and w.camera.far==1850.0)
	print("RUNTIME_TEXTURES_PASS")
	w.queue_free();await process_frame;quit()
