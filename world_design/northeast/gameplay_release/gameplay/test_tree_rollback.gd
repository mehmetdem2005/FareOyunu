extends SceneTree
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(40):await physics_frame
	var count:int=0;var near_count:int=0
	for g:Dictionary in w.groups:
		if not g.has("batch"):continue
		assert(g.near.multimesh.mesh.get_surface_count()==4)
		assert(g.far.multimesh.mesh.get_surface_count()==2)
		assert(not g.has("crown_parts") and not g.has("static_active"))
		if g.tier<2:count+=g.transforms.size()
		if g.tier==0:near_count+=g.transforms.size()
	for b:Dictionary in w.distant_batches.values():count+=b.node.multimesh.visible_instance_count
	assert(count==400 and w.tree_variant_count==16)
	assert(w.camera.far==1850.0 and w.pbr_mode.enabled)
	print("TREE_ROLLBACK_PASS trees=",count," near=",near_count," full_near_surfaces=4")
	w.queue_free();await process_frame;quit()
