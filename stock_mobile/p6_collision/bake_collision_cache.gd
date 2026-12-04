extends SceneTree
# Offline project tool: Godot 4.8 RC1 Mobile + P6 Linux extension.
# Run from a disposable project copy; export the files from user://fare_p6_baked.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var data_dir:="res://northeast/data"
	if args.size()>0:data_dir=args[0]
	var terrain:=Terrain3D.new()
	terrain.data_directory=data_dir
	terrain.collision_mode=0
	terrain.free_editor_textures=false
	var cam:=Camera3D.new()
	root.add_child(cam);cam.current=true
	cam.position=Vector3(16,100,16)
	root.add_child(terrain)
	terrain.set_camera(cam)
	terrain.set_clipmap_target(cam)
	terrain.set_collision_target(cam)
	terrain.material.world_background=0
	await process_frame
	var result:Dictionary=terrain.get_collision().call("bake_full_collision_cache","user://fare_p6_baked")
	if not result.get("ok",false):
		push_error("P6 bake rejected; original collision remains the fallback")
		quit(1)
		return
	var f:=FileAccess.open("user://fare_p6_baked/manifest.json",FileAccess.WRITE)
	if f==null:quit(2);return
	f.store_string(JSON.stringify(result,"\t"));f.close()
	print("FARE_P6_BAKE_PASS ",result.count," ",ProjectSettings.globalize_path("user://fare_p6_baked"))
	terrain.set_physics_process(false)
	root.remove_child(terrain);terrain.free()
	cam.queue_free()
	await process_frame
	quit()
