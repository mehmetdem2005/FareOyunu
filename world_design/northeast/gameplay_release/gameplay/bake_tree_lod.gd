extends SceneTree
const ROOT="res://gameplay/assets/vegetation/"
const GROUNDING=preload("res://gameplay/tree_grounding.gd")
func _initialize():call_deferred("run")
func triangles(m:Mesh)->int:
	var n:int=0
	for i in range(m.get_surface_count()):
		var a:Array=m.surface_get_arrays(i);var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		n+=(idx.size() if not idx.is_empty() else a[Mesh.ARRAY_VERTEX].size())/3
	return n
func reduce(m:Mesh,ratio:float)->ArrayMesh:
	var im:=ImporterMesh.new()
	for i in range(m.get_surface_count()):
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES,m.surface_get_arrays(i),[],{},m.surface_get_material(i),m.surface_get_name(i))
	im.generate_lods(60.0,35.0,[])
	var out:=ArrayMesh.new()
	for i in range(im.get_surface_count()):
		var a:Array=im.get_surface_arrays(i);var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX];var goal:float=idx.size()*ratio
		var best:=idx
		for j in range(im.get_surface_lod_count(i)):
			var candidate:PackedInt32Array=im.get_surface_lod_indices(i,j)
			if candidate.size()<best.size() and candidate.size()>=maxf(3.0,goal*.5):best=candidate
		a[Mesh.ARRAY_INDEX]=best
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);out.surface_set_material(i,im.get_surface_material(i))
	return out
func normalized_mesh(m:Mesh)->ArrayMesh:
	var bounds:AABB=m.get_aabb();var h:float=bounds.size.y
	assert(h>.001)
	var out:=ArrayMesh.new()
	for i in range(m.get_surface_count()):
		var a:Array=m.surface_get_arrays(i);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		for j in range(v.size()):v[j]/=h # maintain root origin from source model
		a[Mesh.ARRAY_VERTEX]=v
		var mat:Material=m.surface_get_material(i)
		if mat is StandardMaterial3D:
			mat.metallic=0.0;mat.roughness=maxf(.8,mat.roughness);mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);out.surface_set_material(i,mat)
	return out
func read_meshes(path:String)->Dictionary:
	var d:=GLTFDocument.new();var s:=GLTFState.new();assert(d.append_from_file(path,s)==OK,path)
	var scene=d.generate_scene(s);var out:Dictionary={}
	for n in scene.find_children("*","MeshInstance3D",true,false):out[str(n.name)]=n.mesh
	scene.free();return out
func run():
	var trees:Dictionary=read_meshes("res://gameplay/assets/pine_seed_variants.glb")
	var info:Array=[]
	for i in range(16):
		var near:Mesh=GROUNDING.tree_mesh(trees["Pine_%d_LOD1"%i]);var proxy:Mesh=reduce(near,.12)
		for j in range(proxy.get_surface_count()):proxy.surface_set_material(j,null)
		assert(ResourceSaver.save(proxy,ROOT+"pine_%d_hlod.res"%i,ResourceSaver.FLAG_COMPRESS)==OK)
		info.append({"name":"pine_%d"%i,"mid":triangles(near),"far":triangles(proxy)})
	var f:=FileAccess.open(ROOT+"tree_models_v56.json",FileAccess.WRITE);f.store_string(JSON.stringify(info,"  "));f.close()
	print("TREE_LOD_BAKE_PASS ",JSON.stringify(info));quit()
