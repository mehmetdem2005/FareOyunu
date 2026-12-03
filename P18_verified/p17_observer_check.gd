extends SceneTree
func _initialize() -> void: call_deferred("check")
func check() -> void:
	for i in range(4): await process_frame
	var s:=current_scene
	s.native_active=true
	s._o_pose(0)
	for i in range(4): await process_frame
	var before:=root.use_occlusion_culling
	s.camera.position.y+=40
	for i in range(4): await process_frame
	var up:=not root.use_occlusion_culling
	s.camera.position.y-=40
	for i in range(4): await process_frame
	var down:=root.use_occlusion_culling
	print("P17_OBSERVER ",JSON.stringify({"pass":before and up and down,"before":before,"high_lift":up,"low_again":down}))
	quit(0 if before and up and down else 2)
