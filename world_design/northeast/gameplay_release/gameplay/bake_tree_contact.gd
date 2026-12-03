extends SceneTree
const G=preload("res://gameplay/tree_grounding.gd")
const ROOT="res://gameplay/assets/"
func _initialize():call_deferred("run")
func ground(space:PhysicsDirectSpaceState3D,ray:PhysicsRayQueryParameters3D,p:Vector3)->float:
	ray.from=p+Vector3.UP*30.0;ray.to=p-Vector3.UP*30.0
	var hit:Dictionary=space.intersect_ray(ray)
	if hit.is_empty():
		ray.from+=Vector3(.007,0,.011);ray.to+=Vector3(.007,0,.011);hit=space.intersect_ray(ray)
		if hit.is_empty():return NAN
		return hit.position.y+(hit.normal.x*.007+hit.normal.z*.011)/maxf(hit.normal.y,.1)
	return hit.position.y
func run():
	var scene=load("res://Kuzeydogu_Adasi.tscn").instantiate();root.add_child(scene)
	var terrain:Terrain3D=scene.get_node("Terrain3D");terrain.collision_mode=3
	for i in range(10):await physics_frame
	var doc:=GLTFDocument.new();var state:=GLTFState.new();assert(doc.append_from_file(ROOT+"pine_seed_variants.glb",state)==OK)
	var trees=doc.generate_scene(state);var variants:Dictionary={}
	for n in trees.find_children("*","MeshInstance3D",true,false):variants[str(n.name)]=n.mesh
	trees.free();assert(variants.size()==32)
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"scatter.json"))
	var space:PhysicsDirectSpaceState3D=scene.get_world_3d().direct_space_state
	var ray:=PhysicsRayQueryParameters3D.new();ray.collision_mask=1;ray.collide_with_areas=false
	var f:=FileAccess.open(ROOT+"tree_ground.bin",FileAccess.WRITE)
	f.store_32(data.trees.size());var max_error:float=0.0;var hits:int=0;var base_hits:int=0
	for a:Array in data.trees:
		var pos:=Vector3(a[0],a[1],a[2]);var g:float=ground(space,ray,pos);assert(is_finite(g))
		max_error=maxf(max_error,absf(g-pos.y));pos.y=g
		var tx:=Transform3D(Basis(Vector3.UP,a[5]).scaled(Vector3.ONE*float(a[4])),pos)
		var mesh:Mesh=variants["Pine_%d_LOD0"%int(a[3])]
		var verts:PackedVector3Array=G.root_surface(mesh)[Mesh.ARRAY_VERTEX]
		f.store_float(g);f.store_32(verts.size())
		for v:Vector3 in verts:
			var p:Vector3=tx*v;var h:float=ground(space,ray,p);assert(is_finite(h),str(p))
			max_error=maxf(max_error,absf(h-terrain.data.get_height(p)));f.store_float(minf(h,terrain.data.get_height(p)));hits+=1
		var base:PackedVector3Array=G.base_surface(mesh)[Mesh.ARRAY_VERTEX]
		f.store_32(base.size())
		for v:Vector3 in base:
			var p:Vector3=tx*v;var h:float=ground(space,ray,p);assert(is_finite(h));f.store_float(minf(h,terrain.data.get_height(p)));base_hits+=1
	f.close()
	print("TREE_GROUND_BAKE_PASS trees=",data.trees.size()," root_vertices=",hits," collar_vertices=",base_hits," max_height_error=",max_error)
	scene.queue_free();await process_frame;quit()
