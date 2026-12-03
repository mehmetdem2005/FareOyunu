extends SceneTree
func _initialize():call_deferred("run")
func tris(m:Mesh)->int:
	var n:int=0
	for j in range(m.get_surface_count()):
		var a:Array=m.surface_get_arrays(j);var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		n+=(idx.size() if not idx.is_empty() else a[Mesh.ARRAY_VERTEX].size())/3
	return n
func workload(w)->Dictionary:
	var out:Dictionary={"tree_triangles":0,"tree_surfaces":0,"root_triangles":0,"root_surfaces":0,"rock_triangles":0,"rock_surfaces":0,"plant_triangles":0,"plant_surfaces":0,"plants":0,"tree_instances":0,"visible_batches":0}
	for g:Dictionary in w.groups:
		if g.has("roots"):
			if g.roots.visible:out.root_triangles+=tris(g.roots.mesh);out.root_surfaces+=g.roots.mesh.get_surface_count()
			if g.has("base") and g.base.visible and g.base.mesh!=null:out.root_triangles+=tris(g.base.mesh);out.root_surfaces+=g.base.mesh.get_surface_count()
			var nodes:Array=[g.near,g.far]
			if g.near.visible and g.has("crown_parts"):
				for part in g.crown_parts:
					out.tree_triangles+=tris(part.multimesh.mesh)*part.multimesh.instance_count
					out.tree_surfaces+=part.multimesh.mesh.get_surface_count();out.visible_batches+=1
			if g.has("distant"):nodes.append(g.distant)
			for n in nodes:
				if not n.visible:continue
				var mm:MultiMesh=n.multimesh;var count:int=mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
				out.tree_instances+=count;out.tree_triangles+=tris(mm.mesh)*count;out.tree_surfaces+=mm.mesh.get_surface_count();out.visible_batches+=1
		else:
			if not g.near.visible:continue
			var mm:MultiMesh=g.near.multimesh;out.rock_triangles+=tris(mm.mesh)*mm.instance_count;out.rock_surfaces+=mm.mesh.get_surface_count()
	if "distant_batches" in w:
		for b:Dictionary in w.distant_batches.values():
			if not b.node.visible:continue
			var mm:MultiMesh=b.node.multimesh;var count:int=mm.visible_instance_count
			out.tree_instances+=count;out.tree_triangles+=tris(mm.mesh)*count;out.tree_surfaces+=mm.mesh.get_surface_count();out.visible_batches+=1
	if "static_tree_cells" in w:
		for cell:Dictionary in w.static_tree_cells.values():
			if not cell.active:continue
			out.tree_instances+=cell.count;out.tree_triangles+=tris(cell.node.mesh);out.tree_surfaces+=cell.node.mesh.get_surface_count();out.visible_batches+=1
	for cell:Dictionary in w.vegetation.loaded.values():
		for g:Dictionary in cell.groups:
			if not g.node.visible:continue
			var mm:MultiMesh=g.node.multimesh;out.plants+=mm.instance_count;out.plant_triangles+=tris(mm.mesh)*mm.instance_count;out.plant_surfaces+=mm.mesh.get_surface_count()
	return out
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(65):await physics_frame
	var p=w.player;p.set_physics_process(false)
	var args:=OS.get_cmdline_user_args();var label:String=args[0] if args.size()>0 else "probe"
	var rows:Array=[]
	for point:Vector3 in [Vector3(650,0,810),Vector3(670,0,896),Vector3(915,0,300),Vector3(1176,0,512)]:
		point.y=w.terrain.data.get_height(point)+.12;p.global_position=point
		w.vegetation.plan();w.refresh_lod()
		for i in range(90):await process_frame
		w.refresh_lod();w.vegetation.refresh()
		var row:Dictionary=workload(w);row.pos=[point.x,point.y,point.z];rows.append(row)
		print("WORKLOAD ",label," ",JSON.stringify(row))
		assert(row.tree_instances==400)
	var f:=FileAccess.open("/tmp/v57_workload_"+label+".json",FileAccess.WRITE);f.store_string(JSON.stringify(rows));f.close()
	w.queue_free();await process_frame;quit()
