extends SceneTree
const G=preload("res://gameplay/tree_grounding.gd")
const T=preload("res://gameplay/tree_batches.gd")
func _initialize():call_deferred("run")
func quant(p:Vector3)->Vector3i:
	return Vector3i(roundi(p.x*1000.0),roundi(p.y*1000.0),roundi(p.z*1000.0))
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(40):await physics_frame
	assert(w.tree_count==400 and w.tree_variant_count==16 and w.tree_site_count==400 and w.rock_count==932)
	var doc:=GLTFDocument.new();var state:=GLTFState.new();assert(doc.append_from_file("res://gameplay/assets/pine_seed_variants.glb",state)==OK)
	var scene=doc.generate_scene(state);var meshes:Dictionary={}
	for n in scene.find_children("*","MeshInstance3D",true,false):meshes[str(n.name)]=n.mesh
	scene.free()
	var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/assets/scatter.json"))
	var file:=FileAccess.open("res://gameplay/assets/tree_ground.bin",FileAccess.READ);assert(file.get_32()==400)
	var sites:Dictionary={};var unique_heights:Dictionary={};var ages:Dictionary={}
	for j in range(400):
		var a:Array=source.trees[j];var site:Dictionary=source.tree_sites[j];var h:float=file.get_float();var count:int=file.get_32();var row:=PackedFloat32Array();row.resize(count)
		for k in range(count):row[k]=file.get_float()
		var base_count:int=file.get_32();var base:=PackedFloat32Array();base.resize(base_count)
		for k in range(base_count):base[k]=file.get_float()
		sites[Vector2i(int(a[0]),int(a[2]))]={"ground":row,"base_ground":base,"variant":int(a[3]),"height":h}
		ages[int(site.age)]=true
		var mesh:Mesh=meshes["Pine_%d_LOD0"%int(a[3])];unique_heights[mesh.get_aabb().size.y]=true
	assert(ages.size()==16 and unique_heights.size()==16)
	var verts:int=0;var lower:int=0;var max_lower:float=-INF;var max_center:float=0.0;var seen:Dictionary={};var collars:int=0;var base_lower:int=0;var base_max_gap:float=-INF
	for g:Dictionary in w.groups:
		if not g.has("roots"):continue
		var v:PackedVector3Array=g.roots.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var actual:Dictionary={};var expected:Dictionary={}
		for pos:Vector3 in v:
			var k:=quant(pos);actual[k]=int(actual.get(k,0))+1
		var bm:Mesh=G.fit_base(g.base_source,g.transforms,g.base_rows,g.center)
		var bv:PackedVector3Array=bm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX];var actual_base:Dictionary={};var expected_base:Dictionary={}
		for pos:Vector3 in bv:
			var k:=quant(pos);actual_base[k]=int(actual_base.get(k,0))+1
		for tx:Transform3D in g.transforms:
			var key:=Vector2i(roundi(tx.origin.x),roundi(tx.origin.z));assert(sites.has(key) and not seen.has(key));seen[key]=true
			var site:Dictionary=sites[key];var mesh:Mesh=meshes["Pine_%d_LOD0"%site.variant]
			var sv:PackedVector3Array=G.root_surface(mesh)[Mesh.ARRAY_VERTEX];var ground:PackedFloat32Array=site.ground
			assert(sv.size()==ground.size());max_center=maxf(max_center,absf(tx.origin.y-site.height))
			var radius:float=G.footprint(mesh)
			for j in range(sv.size()):
				var p:Vector3=tx*sv[j];var r:float=Vector2(sv[j].x,sv[j].z).length()/maxf(radius,.001)
				p.y+=smoothstep(.22,.65,r)*(ground[j]-tx.origin.y-.08)
				if sv[j].y<-.005:
					p.y=minf(p.y,ground[j]-.04);lower+=1;max_lower=maxf(max_lower,p.y-ground[j])
				if r>.45:p.y=minf(p.y,ground[j]+lerpf(.04,-.15,smoothstep(.45,1.0,r)))
				var k:=quant(p-g.center);expected[k]=int(expected.get(k,0))+1;verts+=1
			var bsv:PackedVector3Array=G.base_surface(mesh)[Mesh.ARRAY_VERTEX];var bh:PackedFloat32Array=site.base_ground
			assert(bsv.size()==bh.size())
			for j in range(bsv.size()):
				var p:Vector3=tx*bsv[j];p.y+=(1.0-smoothstep(0.0,G.COLLAR_HEIGHT,bsv[j].y))*(bh[j]-tx.origin.y)
				if bsv[j].y<=0.0:
					p.y=minf(p.y,bh[j]-.04);base_lower+=1;base_max_gap=maxf(base_max_gap,p.y-bh[j])
				var r:float=Vector2(bsv[j].x,bsv[j].z).length()/maxf(radius,.001)
				var fade:float=smoothstep(.25,.5,r)*(1.0-smoothstep(.12,G.COLLAR_HEIGHT,bsv[j].y))
				p.y=lerpf(p.y,minf(p.y,bh[j]-.12),fade)
				var k:=quant(p-g.center);expected_base[k]=int(expected_base.get(k,0))+1;collars+=1
		assert(actual==expected and actual_base==expected_base,"Mesh vertex set mismatch")
	assert(verts==150000 and collars==515893 and seen.size()==400 and max_center<.0002 and max_lower<-.035 and base_max_gap<-.035)
	# Batched far proxies represent each actual tree once; no lost silhouettes.
	var count:int=0;var groups:int=0
	for g:Dictionary in w.groups:
		if not g.has("batch"):continue
		assert(g.tier>=0 and g.tier<=2)
		if g.tier<2:count+=g.transforms.size()
		groups+=1
	for b:Dictionary in w.distant_batches.values():count+=b.node.multimesh.visible_instance_count
	for cell:Dictionary in w.static_tree_cells.values():
		if cell.active:count+=cell.count
	assert(count==400 and w.distant_batches.size()<groups)
	print("TREE_SUPPORT_PASS ages=",ages.size()," heights=",unique_heights.size()," vertices=",verts," lower_vertices=",lower," max_lower_gap=",max_lower," collar_vertices=",collars," collar_lower_gap=",base_max_gap," center_error=",max_center," instances=",count," batch_count=",w.distant_batches.size())
	w.queue_free();await process_frame;quit()
