extends SceneTree
const G=preload("res://gameplay/tree_grounding.gd")
const Q=preload("res://gameplay/tree_lod_quality.gd")
const OUT="res://gameplay/assets/tree_quality/"
func _initialize():call_deferred("run")
func store(mesh:Mesh,name:String)->Dictionary:
	var m:Mesh=Q.with_native_lods(mesh);var n:int=Q.triangles(m)
	var im:=ImporterMesh.from_mesh(m);var info:Array=[]
	for i in range(im.get_surface_count()):
		var levels:Array=[];var material:Material=m.surface_get_material(i)
		for j in range(im.get_surface_lod_count(i)):levels.append([im.get_surface_lod_size(i,j),im.get_surface_lod_indices(i,j).size()/3])
		info.append({"material":material.resource_name,"triangles":m.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size()/3,"lods":levels})
		m.surface_set_material(i,null)
	assert(ResourceSaver.save(m,OUT+name+".res",ResourceSaver.FLAG_COMPRESS)==OK)
	return {"name":name,"triangles":n,"surfaces":info}
func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var doc:=GLTFDocument.new();var st:=GLTFState.new();assert(doc.append_from_file("res://gameplay/assets/pine_seed_variants.glb",st)==OK)
	var scene:=doc.generate_scene(st);var meshes:Dictionary={};var report:Array=[]
	for n in scene.find_children("*","MeshInstance3D",true,false):meshes[str(n.name)]=n.mesh
	for i in range(16):
		var high:Mesh=G.tree_mesh(meshes["Pine_%d_LOD0"%i],true)
		var mid:Mesh=G.tree_mesh(meshes["Pine_%d_LOD1"%i])
		var sum:int=0;var parts:Array=Q.source_parts(high)
		for j in range(parts.size()):
			if parts[j].get_surface_count()==0:continue
			var row:=store(parts[j],"pine_%d_part_%d"%[i,j]);sum+=row.triangles;report.append(row)
		assert(sum==Q.triangles(high))
		report.append(store(mid,"pine_%d_mid"%i))
	var f:=FileAccess.open(OUT+"manifest.json",FileAccess.WRITE);f.store_string(JSON.stringify(report,"  "));f.close()
	print("TREE_QUALITY_BAKE_PASS variants=16 resources=",report.size());scene.free();quit()
