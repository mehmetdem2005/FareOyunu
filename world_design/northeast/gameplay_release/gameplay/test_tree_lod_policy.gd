extends SceneTree
const Q=preload("res://gameplay/tree_lod_quality.gd")
const T=preload("res://gameplay/tree_batches.gd")
func _initialize():call_deferred("run")
func run():
	var source:=ArrayMesh.new();var trunk:=StandardMaterial3D.new();trunk.resource_name="trunk_a";var needles:=StandardMaterial3D.new();needles.resource_name="Needles"
	var s:=SphereMesh.new();s.radial_segments=32;s.rings=16
	var a:Array=s.get_mesh_arrays();source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);source.surface_set_material(0,trunk)
	var card:=QuadMesh.new();var ca:Array=card.get_mesh_arrays();source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ca);source.surface_set_material(1,needles)
	var parts:=Q.source_parts(source);var total:int=0
	for p:Mesh in parts:
		if p.get_surface_count()==0:continue
		total+=Q.triangles(p)
		var lod:Mesh=Q.with_native_lods(p);assert(Q.triangles(lod)==Q.triangles(p))
		var im:=ImporterMesh.from_mesh(lod)
		for i in range(im.get_surface_count()):
			if lod.surface_get_name(i)=="Needles":assert(im.get_surface_lod_count(i)==0)
	assert(total==Q.triangles(source))
	var tx:=Transform3D(Basis.IDENTITY,Vector3(10,2,3))
	assert(T.selected_transforms([{"tier":2,"static_active":true,"transforms":[tx]},{"tier":2,"static_active":false,"transforms":[tx]}])==[tx])
	assert(Q.choose([.01,.05,.20],10,100,350)==1 and Q.choose([.01,.05,.20],10,1000,350)==3)
	print("TREE_LOD_POLICY_PASS partition_triangle_conservation alpha_cards native_lod static_exclusivity")
	quit()
