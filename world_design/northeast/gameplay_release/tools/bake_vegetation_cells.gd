extends SceneTree
const STREAM=preload("res://gameplay/vegetation_stream.gd")
func _initialize():call_deferred("bake")
func bake():
	var actor:=Node3D.new()
	root.add_child(actor)
	var stream=STREAM.new()
	root.add_child(stream)
	stream.configure(actor)
	stream.use_bake=false
	var dir:=ProjectSettings.globalize_path(STREAM.BAKE_DIR)
	if DirAccess.make_dir_recursive_absolute(dir)!=OK:
		quit(1)
		return
	for key:Vector2i in stream.index:
		var result:Dictionary={}
		stream.prepare_cell(key,result)
		result.signature=stream.bake_signature
		var file:=FileAccess.open(dir.path_join("%d_%d.bin"%[key.x,key.y]),FileAccess.WRITE)
		if file==null:
			quit(1)
			return
		file.store_var(result)
		file.close()
	var marker:=FileAccess.open(dir.path_join("v1_"+stream.bake_signature+".ok"),FileAccess.WRITE)
	if marker==null:
		quit(1)
		return
	marker.close()
	quit()
