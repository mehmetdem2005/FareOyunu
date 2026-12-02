extends Node3D
const Land=preload("res://archipelago/landscape.gd")
const MODEL_IDS:=["pine_tree_01","island_tree_03","boulder_01"]
var batches: Dictionary={}
var rng:=RandomNumberGenerator.new()
var counts: Dictionary={}
var triangles: Dictionary={}
func parts(id: String) -> Array:
	var scene:=load("res://archipelago/models/"+id+"/model.gltf") as PackedScene
	if scene==null:
		return []
	var obj:=scene.instantiate() as Node3D
	var out: Array=[]
	var bounds:=AABB()
	var first:=true
	for n: Node in obj.find_children("*","MeshInstance3D",true,false):
		var m:=n as MeshInstance3D
		if m.mesh==null:
			continue
		var xf:=Transform3D.IDENTITY
		var at: Node=m
		while at is Node3D:
			xf=(at as Node3D).transform*xf
			if at==obj:
				break
			at=at.get_parent()
		var a: AABB=xf*m.mesh.get_aabb()
		bounds=a if first else bounds.merge(a)
		first=false
		var copy: Mesh=m.mesh.duplicate() as Mesh
		for s in range(copy.get_surface_count()):
			if m.get_active_material(s)!=null:
				copy.surface_set_material(s,m.get_active_material(s))
		out.append({"mesh":copy,"xf":xf})
	obj.free()
	if first or bounds.size.y<.01:
		return []
	var normalizer:=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE/bounds.size.y),Vector3(-bounds.get_center().x,-bounds.position.y,-bounds.get_center().z)/bounds.size.y)
	for p: Dictionary in out:
		p.xf=normalizer*p.xf
	return out
func build(land: Land) -> bool:
	rng.seed=81023
	var assets: Dictionary={}
	for id in MODEL_IDS:
		assets[id]=parts(id)
		if assets[id].is_empty():
			push_error("ARCHIPELAGO_ASSET_FAIL "+id)
			return false
		counts[id]=0
		var tri:=0
		for part: Dictionary in assets[id]:
			var mesh: Mesh=part.mesh
			for surface in range(mesh.get_surface_count()):
				var arrays: Array=mesh.surface_get_arrays(surface)
				var indices: Variant=arrays[Mesh.ARRAY_INDEX]
				var vertices: Variant=arrays[Mesh.ARRAY_VERTEX]
				var size: int=indices.size() if indices!=null and indices.size()>0 else vertices.size()
				tri+=int(size/3.0)
		triangles[id]=tri
	# 8m candidate grid with deterministic jitter, habitat and slope gates.
	for z in range(8,504,8):
		for x in range(8,504,8):
			var p:=Vector2(x+rng.randf_range(-3,3),z+rng.randf_range(-3,3))
			var h: float=land.height(p.x,p.y)
			if h<2.2 or h<land.water_level(p.x,p.y)+.8:
				continue
			if Vector2(land.height(p.x+.5,p.y)-land.height(p.x-.5,p.y),land.height(p.x,p.y+.5)-land.height(p.x,p.y-.5)).length()>1.0:
				continue
			var id: String
			var scale: float
			if rng.randf()<.20:
				id="boulder_01"
				scale=rng.randf_range(.38,2.1)
			elif rng.randf()<(.42 if p.x>270 and p.y>270 else .20):
				id="pine_tree_01" if h>8.0 else "island_tree_03"
				scale=rng.randf_range(5.5,12.5) if id=="pine_tree_01" else rng.randf_range(3.0,6.0)
			else:
				continue
			var cell:=Vector2i(floori(p.x/32.0),floori(p.y/32.0))
			var key:=str(cell.x)+":"+str(cell.y)+":"+id
			if not batches.has(key):
				batches[key]={"id":id,"transforms":[]}
			var basis:=Basis(Vector3.UP,rng.randf_range(0,TAU)).scaled(Vector3.ONE*scale)
			batches[key].transforms.append(Transform3D(basis,Vector3(p.x,h-.08,p.y)))
			counts[id]+=1
			# Real 3D visual meshes; simplified trunk/boulder colliders.
			var body:=StaticBody3D.new()
			body.position=Vector3(p.x,h+scale*.30,p.y)
			var shape:=CollisionShape3D.new()
			var cyl:=CylinderShape3D.new()
			cyl.height=scale*.65
			cyl.radius=scale*(.30 if id=="boulder_01" else .035)
			shape.shape=cyl
			body.add_child(shape)
			add_child(body)
	for b: Dictionary in batches.values():
		for part: Dictionary in assets[b.id]:
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=part.mesh
			mm.instance_count=b.transforms.size()
			for i in range(mm.instance_count):
				mm.set_instance_transform(i,b.transforms[i]*part.xf)
			var node:=MultiMeshInstance3D.new()
			node.multimesh=mm
			node.visibility_range_end=160.0
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
	var total:=0
	for id in MODEL_IDS:
		total+=int(counts[id])*int(triangles[id])
	print("ARCHIPELAGO_MODEL_TRIANGLES ",JSON.stringify(triangles)," full_world_unreduced=",total," sector_batches=",batches.size())
	print("ARCHIPELAGO_VEGETATION ",JSON.stringify(counts))
	return int(counts["pine_tree_01"])>0 and int(counts["island_tree_03"])>0 and int(counts["boulder_01"])>0
