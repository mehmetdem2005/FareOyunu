extends Node3D
const Land=preload("res://archipelago/landscape.gd")
const MODEL_IDS:=["pine_tree_01","island_tree_03","boulder_01"]
var batches: Dictionary={}
var rng:=RandomNumberGenerator.new()
var counts: Dictionary={}
var triangles: Dictionary={}
var lod_nodes: Dictionary={}
var active_lods: Dictionary={}
var lod_elapsed:=0.0
var last_lod_pos:=Vector3(INF,INF,INF)
var budget_peak:=0
var overview_mode:=false
const CAPS: Dictionary={"pine_tree_01":[1900,650,220],"island_tree_03":[1800,650,220],"boulder_01":[300,100,40]}
const WORLD_CAP:=600000
func parts(id: String,lod: int) -> Array:
	var scene:=load("res://archipelago/models/"+id+"_lod"+str(lod)+".glb") as PackedScene
	if scene==null:
		return []
	var obj:=scene.instantiate() as Node3D
	var out: Array=[]
	var bounds:=AABB()
	var first:=true
	var nodes: Array[Node]=obj.find_children("*","MeshInstance3D",true,false)
	if obj is MeshInstance3D:
		nodes.push_front(obj)
	for n: Node in nodes:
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
		assets[id]=[]
		triangles[id]=[]
		counts[id]=0
		for lod in range(3):
			var meshes: Array=parts(id,lod)
			if meshes.is_empty():
				push_error("ARCHIPELAGO_ASSET_FAIL "+id+" LOD "+str(lod))
				return false
			var tri:=0
			for part: Dictionary in meshes:
				var mesh: Mesh=part.mesh
				for surface in range(mesh.get_surface_count()):
					var arrays: Array=mesh.surface_get_arrays(surface)
					var indices: Variant=arrays[Mesh.ARRAY_INDEX]
					var vertices: Variant=arrays[Mesh.ARRAY_VERTEX]
					var size: int=indices.size() if indices!=null and indices.size()>0 else vertices.size()
					tri+=int(size/3.0)
			if tri<=0 or tri>int(CAPS[id][lod]):
				push_error("ARCHIPELAGO_ASSET_FAIL triangle cap "+id+" "+str(tri))
				return false
			if lod>0 and tri>=int(triangles[id][lod-1]):
				push_error("ARCHIPELAGO_ASSET_FAIL LOD order "+id)
				return false
			assets[id].append(meshes)
			triangles[id].append(tri)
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
				batches[key]={"id":id,"transforms":[],"center":Vector3(cell.x*32+16,h,cell.y*32+16)}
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
	var total:=0
	for id in MODEL_IDS:
		total+=int(counts[id])*int(triangles[id][0])
	if total>WORLD_CAP:
		push_error("ARCHIPELAGO_ASSET_FAIL world triangle cap "+str(total))
		return false
	for key: String in batches:
		var b: Dictionary=batches[key]
		lod_nodes[key]=[]
		active_lods[key]=-1
		for lod in range(3):
			var group:=Node3D.new()
			group.name="LOD"+str(lod)
			group.visible=false
			add_child(group)
			for part: Dictionary in assets[b.id][lod]:
				var mm:=MultiMesh.new()
				mm.transform_format=MultiMesh.TRANSFORM_3D
				mm.mesh=part.mesh
				mm.instance_count=b.transforms.size()
				for i in range(mm.instance_count):
					mm.set_instance_transform(i,b.transforms[i]*part.xf)
				var node:=MultiMeshInstance3D.new()
				node.multimesh=mm
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				group.add_child(node)
			lod_nodes[key].append(group)
	print("ARCHIPELAGO_MODEL_TRIANGLES ",JSON.stringify(triangles)," all_near_upper_bound=",total," sector_batches=",batches.size())
	print("ARCHIPELAGO_VEGETATION ",JSON.stringify(counts))
	return int(counts["pine_tree_01"])>0 and int(counts["island_tree_03"])>0 and int(counts["boulder_01"])>0
func update_lods(camera_pos: Vector3,overview: bool=false) -> void:
	var active_triangles:=0
	for key: String in batches:
		var b: Dictionary=batches[key]
		var dist:=maxf(0.0,Vector2(camera_pos.x-b.center.x,camera_pos.z-b.center.z).length()-23.0)
		var old: int=active_lods[key]
		var lod: int=-1
		if overview:
			lod=2
		elif dist<24.0 or (old==0 and dist<29.0):
			lod=0
		elif dist<65.0 or (old==1 and dist<71.0):
			lod=1
		elif dist<160.0 or (old==2 and dist<166.0):
			lod=2
		if old!=lod:
			if old>=0:
				lod_nodes[key][old].visible=false
			if lod>=0:
				lod_nodes[key][lod].visible=true
			active_lods[key]=lod
		if lod>=0:
			active_triangles+=b.transforms.size()*int(triangles[b.id][lod])
	budget_peak=maxi(budget_peak,active_triangles)
	set_meta("active_triangles_upper_bound",active_triangles)
func _process(dt: float) -> void:
	if overview_mode:
		return
	lod_elapsed+=dt
	if lod_elapsed<.2:
		return
	lod_elapsed=0.0
	var cam:=get_viewport().get_camera_3d()
	if cam!=null and (not last_lod_pos.is_finite() or last_lod_pos.distance_squared_to(cam.global_position)>1.0):
		last_lod_pos=cam.global_position
		update_lods(cam.global_position)
