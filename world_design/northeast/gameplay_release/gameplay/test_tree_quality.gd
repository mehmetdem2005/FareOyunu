extends SceneTree
const Q=preload("res://gameplay/tree_lod_quality.gd")
const G=preload("res://gameplay/tree_grounding.gd")
func _initialize():call_deferred("run")
func key(a:Array,i:int)->String:
	return str(a[Mesh.ARRAY_VERTEX][i])+"|"+str(a[Mesh.ARRAY_TEX_UV][i])
func multiset(mesh:Mesh,out:Dictionary):
	for i in range(mesh.get_surface_count()):
		var a:Array=mesh.surface_get_arrays(i);var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX];var mat:String=mesh.surface_get_name(i)
		if mat.is_empty() and mesh.surface_get_material(i)!=null:mat=mesh.surface_get_material(i).resource_name
		for j in range(0,ids.size(),3):
			var k:String=mat+"|"+key(a,ids[j])+"|"+key(a,ids[j+1])+"|"+key(a,ids[j+2]);out[k]=int(out.get(k,0))+1
func run():
	assert(Q.focal_pixels(405.0,62.0)<Q.focal_pixels(540.0,62.0))
	assert(Q.choose([.01,.05,.20],10,100,350)==1)
	assert(Q.choose([.01,.05,.20],10,1000,350)==3)
	var doc:=GLTFDocument.new();var st:=GLTFState.new();assert(doc.append_from_file("res://gameplay/assets/pine_seed_variants.glb",st)==OK)
	var scene:=doc.generate_scene(st);var meshes:Dictionary={}
	for n in scene.find_children("*","MeshInstance3D",true,false):meshes[str(n.name)]=n.mesh
	var full:int=0;var lods:int=0;var min_tri:int=0
	for i in range(16):
		var high:Mesh=G.tree_mesh(meshes["Pine_%d_LOD0"%i],true);var old:Dictionary={};var actual:Dictionary={};multiset(high,old)
		for j in range(4):
			var p:Mesh=load("res://gameplay/assets/tree_quality/pine_%d_part_%d.res"%[i,j]);assert(p!=null);multiset(p,actual)
			var im:=ImporterMesh.from_mesh(p)
			for k in range(im.get_surface_count()):
				var prev:int=im.get_surface_arrays(k)[Mesh.ARRAY_INDEX].size();full+=prev/3
				if p.surface_get_name(k)=="Needles":assert(im.get_surface_lod_count(k)==0)
				for l in range(im.get_surface_lod_count(k)):
					var ix:=im.get_surface_lod_indices(k,l);assert(ix.size()<prev and ix.size()>0);prev=ix.size();lods+=1
				min_tri+=prev/3
		assert(old==actual,"Source triangles changed, variant "+str(i))
	print("TREE_QUALITY_PASS variants=16 source_triangles=",full," lod_levels=",lods," coarsest_triangles=",min_tri," alpha_cards_unchanged")
	scene.free();quit()
