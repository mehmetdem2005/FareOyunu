extends Node3D
## Static baked layout, never synthesize plants or positions at runtime.
const ROOT="res://gameplay/assets/vegetation/"
const POLICY=preload("res://gameplay/visibility_policy.gd")
const CELL:int=24
const LOAD_RADIUS:float=108.0
const EVICT_RADIUS:float=132.0
const GRASS_NEAR:float=12.0
const GRASS_FAR:float=53.0
const SHRUB_NEAR:float=20.0
const SHRUB_FAR:float=104.0
const MAX_BUILD_PER_FRAME:int=2
var actor:Node3D
var records:PackedByteArray
var index:Dictionary={}
var loaded:Dictionary={}
var queue:Array[Vector2i]=[]
var near_meshes:Array[Mesh]=[]
var far_meshes:Array[Mesh]=[]
var last_cell:=Vector2i(-9999,-9999)
var eviction_origin:=Vector2(INF,INF)
var evacuation_pending:=false
var clock:float=0.0
var last_refresh_pos:=Vector3(INF,INF,INF)
var total_count:int=0
var grass_count:int=0
var shrub_count:int=0
var built_count:int=0
func configure(player:Node3D):
	actor=player
	var meta:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"layout.json"))
	records=FileAccess.get_file_as_bytes(ROOT+"layout.bin");total_count=int(meta.records);grass_count=int(meta.grass);shrub_count=int(meta.shrubs)
	assert(records.size()==total_count*24 and int(meta.cell_size)==CELL)
	for s:String in meta.cells:
		var parts:=s.split(",");index[Vector2i(int(parts[0]),int(parts[1]))]=meta.cells[s]
	var materials:Array[Material]=[]
	for name in ["grass_medium_01","grass_medium_02","shrub_03_a","shrub_sorrel_01"]:
		var mat:Material=load(ROOT+"mat_"+name+".res");assert(mat!=null)
		if mat is BaseMaterial3D:
			mat.distance_fade_mode=BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
			mat.distance_fade_min_distance=.45;mat.distance_fade_max_distance=1.55
		materials.append(mat)
	for i in range(5):
		var a:Mesh=load(ROOT+"plant_%d_near.res"%i);var b:Mesh=load(ROOT+"plant_%d_far.res"%i)
		assert(a!=null and b!=null)
		var mid:int=[0,0,1,2,3][i];var fid:int=0 if i==2 else mid
		for j in range(a.get_surface_count()):a.surface_set_material(j,materials[mid])
		for j in range(b.get_surface_count()):b.surface_set_material(j,materials[fid])
		near_meshes.append(a);far_meshes.append(b)
	plan()
	# Immediate spawn neighborhood is ready before gameplay; remaining cells budgeted.
	for i in range(mini(9,queue.size())):build_cell(queue.pop_front())
	refresh()
	print("VEGETATION_READY records=",total_count," grass=",grass_count," shrubs=",shrub_count," cells=",index.size())
func cell_at(pos:Vector3)->Vector2i:
	return Vector2i(floori(pos.x/CELL),floori(pos.z/CELL))
func distance_cell(key:Vector2i)->float:
	return POLICY.range_to_box(actor.global_position,AABB(Vector3(key.x*CELL,0,key.y*CELL),Vector3(CELL,0,CELL)))
func plan():
	last_cell=cell_at(actor.global_position);queue.clear()
	var radius:int=ceili(LOAD_RADIUS/CELL)+1
	for z in range(last_cell.y-radius,last_cell.y+radius+1):
		for x in range(last_cell.x-radius,last_cell.x+radius+1):
			var key:=Vector2i(x,z)
			if index.has(key) and not loaded.has(key) and distance_cell(key)<=LOAD_RADIUS:queue.append(key)
	queue.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return distance_cell(a)<distance_cell(b))
func build_cell(key:Vector2i):
	if loaded.has(key) or not index.has(key):return
	var span:Array=index[key];var trans:Array=[[],[],[],[],[]];var center:=Vector3(key.x*CELL,0,key.y*CELL)
	for j in range(int(span[0]),int(span[0])+int(span[1])):
		var o:int=j*24;var variant:int=int(records.decode_float(o+12));var scale_factor:float=records.decode_float(o+16)
		var pos:=Vector3(records.decode_float(o),records.decode_float(o+8),records.decode_float(o+4))-center
		var tx:=Transform3D(Basis(Vector3.UP,records.decode_float(o+20)).scaled(Vector3.ONE*scale_factor),pos)
		trans[variant].append(tx)
	var n:=Node3D.new();add_child(n);n.position=center;var groups:Array=[]
	for i in range(5):
		if trans[i].is_empty():continue
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=far_meshes[i];mm.instance_count=trans[i].size()
		var bounds:AABB;var first:bool=true
		var base:AABB=near_meshes[i].get_aabb().merge(far_meshes[i].get_aabb())
		for j in range(trans[i].size()):
			var tx:Transform3D=trans[i][j];mm.set_instance_transform(j,tx)
			var aabb:AABB=tx*base
			bounds=aabb if first else bounds.merge(aabb);first=false
		mm.custom_aabb=bounds.grow(.05)
		var inst:=MultiMeshInstance3D.new();inst.multimesh=mm;inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;n.add_child(inst)
		groups.append({"node":inst,"variant":i,"tier":-1,"bounds":AABB(bounds.position+center,bounds.size)})
	loaded[key]={"node":n,"groups":groups};built_count+=1
	refresh_cell(key)
func refresh_cell(key:Vector2i):
	for g:Dictionary in loaded[key].groups:
		var id:int=g.variant;var shrub:bool=id>=3
		var near:float=SHRUB_NEAR if shrub else GRASS_NEAR;var far:float=SHRUB_FAR if shrub else GRASS_FAR
		var d:float=POLICY.range_to_box(actor.global_position,g.bounds)
		var previous:int=g.tier;var tier:int=0 if d<near else (1 if d<far else 2)
		if previous==0 and d<near+3:tier=0
		elif previous==1 and d>=near-3 and d<far+3:tier=1
		elif previous==2 and d>=far-3:tier=2
		if tier==previous:continue
		g.node.visible=tier!=2
		if tier!=2:g.node.multimesh.mesh=near_meshes[id] if tier==0 else far_meshes[id]
		g.tier=tier
func refresh():
	last_refresh_pos=actor.global_position
	for key:Vector2i in loaded:refresh_cell(key)
func _process(dt:float):
	if not is_instance_valid(actor):return
	clock+=dt
	if clock>=.15:
		clock=0.0
		if cell_at(actor.global_position)!=last_cell:plan()
		if not last_refresh_pos.is_finite() or Vector2(actor.global_position.x-last_refresh_pos.x,actor.global_position.z-last_refresh_pos.z).length_squared()>=1.0:refresh()
		var origin:=Vector2(actor.global_position.x,actor.global_position.z)
		if origin!=eviction_origin or evacuation_pending:
			eviction_origin=origin
			evacuation_pending=false
			var evicted:=0
			for key:Vector2i in loaded.keys():
				if distance_cell(key)<=EVICT_RADIUS:continue
				loaded[key].node.queue_free()
				loaded.erase(key)
				evicted+=1
				if evicted==2:
					evacuation_pending=true
					break
	var build_start:=Time.get_ticks_usec()
	for i in range(mini(MAX_BUILD_PER_FRAME,queue.size())):
		var key:Vector2i=queue.pop_front()
		if distance_cell(key)<=LOAD_RADIUS:build_cell(key)
		if Time.get_ticks_usec()-build_start>=750:break
