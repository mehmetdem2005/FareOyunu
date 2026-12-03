extends SceneTree
const Q=preload("res://gameplay/tree_lod_quality.gd")
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(30):await physics_frame
	w.player.set_physics_process(false)
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/assets/tree_quality/cells.json"));assert(meta.size()==62 and w.static_tree_cells.size()==62)
	var count:int=0;var merged_tri:int=0;var source_tri:int=0
	for key:Vector2i in w.static_tree_cells:
		var c:Dictionary=w.static_tree_cells[key];var row:Dictionary=meta["cell_%d_%d"%[key.x,key.y]]
		assert(c.count==int(row.count) and Q.triangles(c.node.mesh)==int(row.triangles))
		count+=c.count;merged_tri+=Q.triangles(c.node.mesh)
		for g:Dictionary in c.groups:
			var m:Mesh=w.distant_batches[g.batch].node.multimesh.mesh
			source_tri+=Q.triangles(m)*g.transforms.size()
	assert(count==400 and merged_tri==source_tri)
	var samples:Array=[Vector3(650,0,810),Vector3(670,0,896),Vector3(915,0,300),Vector3(1176,0,512),Vector3(350,0,650)]
	for pos:Vector3 in samples:
		pos.y=w.terrain.data.get_height(pos)+.15;w.player.global_position=pos;w.refresh_lod()
		var represented:int=0;var static_count:int=0;var dynamic_count:int=0;var groups:int=0
		for c:Dictionary in w.static_tree_cells.values():
			var all_far:bool=true
			for g:Dictionary in c.groups:
				if g.tier!=2:all_far=false
				assert(bool(g.static_active)==bool(c.active))
				assert(g.crown_parts.size()==3 if g.tier==0 else g.crown_parts.is_empty())
				if g.tier<2:represented+=g.transforms.size()
			assert(c.active==all_far and c.node.visible==all_far)
			if c.active:represented+=c.count;static_count+=c.count;groups+=1
		for b:Dictionary in w.distant_batches.values():
			var expected:int=0
			for g:Dictionary in b.groups:
				if g.tier==2 and not g.static_active:expected+=g.transforms.size()
			assert(b.node.multimesh.visible_instance_count==expected)
			represented+=expected;dynamic_count+=expected
		assert(represented==400)
		print("HLOD_ROUTE pos=",pos," static=",static_count," dynamic_far=",dynamic_count," cells=",groups," total=",represented)
	print("TREE_HLOD_CELLS_PASS cells=62 exact_source_triangles=",merged_tri," route_samples=",samples.size())
	w.queue_free();await process_frame;quit()
