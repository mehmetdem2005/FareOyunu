extends Node3D
## Static baked layout, never synthesize plants or positions at runtime.
const ROOT="res://gameplay/assets/vegetation/"
const POLICY=preload("res://gameplay/visibility_policy.gd")
const LOD_CERT=preload("res://gameplay/vegetation_lod_certificate.gd")
const CELL:int=24
const LOAD_RADIUS:float=108.0
const EVICT_RADIUS:float=132.0
const GRASS_NEAR:float=12.0
const GRASS_FAR:float=53.0
const SHRUB_NEAR:float=20.0
const SHRUB_FAR:float=104.0
const MAX_BUILD_PER_FRAME:int=2
var actor:Node3D
const BAKE_DIR="res://gameplay/assets/vegetation/cell_buffers/"
var bake_signature:String=""
var use_bake:bool=false
var task_id:int=-1
var preparing_key:=Vector2i.ZERO
var prepared:Dictionary={}
var variant_bounds:Array[AABB]=[]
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
var diag_prepare_us:int=0
var diag_install_us:int=0
var diag_install_peak_us:int=0
var diag_installs:int=0
var diag_evictions:int=0
var diag_read_us:int=0
var diag_read_bytes:int=0
var diag_worker_wait_us:int=0
var diag_worker_tasks:int=0
var diag_worker_roundtrip_us:int=0
var diag_worker_submitted_us:int=0
var diag_worker_queue_upper_us:int=0
var diag_pending_polls:int=0
var diag_plan_us:int=0
var diag_refresh_us:int=0
var diag_tier_switches:int=0
var certificate_enabled:bool=true
var diag_cell_checks:int=0
var diag_cell_skips:int=0
var diag_group_checks:int=0
var diag_refresh_calls:int=0
var diag_refresh_peak_us:int=0
func configure(player:Node3D):
	actor=player
	certificate_enabled=not FileAccess.file_exists("user://fare_r1_vegetation_baseline")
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
		variant_bounds.append(a.get_aabb().merge(b.get_aabb()))
	var signature:=HashingContext.new()
	signature.start(HashingContext.HASH_SHA256)
	signature.update(records)
	signature.update(var_to_bytes(variant_bounds))
	signature.update(JSON.stringify(meta).to_utf8_buffer())
	bake_signature=signature.finish().hex_encode()
	use_bake=FileAccess.file_exists(BAKE_DIR+"v1_"+bake_signature+".ok")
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
	var started:=Time.get_ticks_usec()
	last_cell=cell_at(actor.global_position);queue.clear()
	var radius:int=ceili(LOAD_RADIUS/CELL)+1
	var distances:Dictionary={}
	for z in range(last_cell.y-radius,last_cell.y+radius+1):
		for x in range(last_cell.x-radius,last_cell.x+radius+1):
			var key:=Vector2i(x,z)
			if index.has(key) and not loaded.has(key):
				var distance:=distance_cell(key)
				if distance<=LOAD_RADIUS:
					queue.append(key);distances[key]=distance
	queue.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return distances[a]<distances[b])
	diag_plan_us+=Time.get_ticks_usec()-started
func build_cell(key:Vector2i):
	if loaded.has(key) or not index.has(key):return
	var result:Dictionary={}
	prepare_cell(key,result)
	install_cell(key,result)

func prepare_cell(key:Vector2i,result:Dictionary):
	var started:=Time.get_ticks_usec()
	result["worker_start_us"]=started
	if use_bake:
		var read_started:=Time.get_ticks_usec()
		var saved:=FileAccess.open(BAKE_DIR+("%d_%d.bin"%[key.x,key.y]),FileAccess.READ)
		if saved!=null:
			var packed=saved.get_var(false)
			result["read_bytes"]=saved.get_position()
			result["read_us"]=Time.get_ticks_usec()-read_started
			if packed is Dictionary and packed.get("signature")==bake_signature and packed.has("boxes") and packed.has("buffers"):
				result.merge(packed)
				result["prepare_us"]=Time.get_ticks_usec()-started
				return
	var span:Array=index[key]
	var center:=Vector3(key.x*CELL,0,key.y*CELL)
	var buffers:Array[PackedFloat32Array]=[]
	var boxes:Array[AABB]=[]
	for i in range(5):
		buffers.append(PackedFloat32Array())
		boxes.append(AABB())
	for j in range(int(span[0]),int(span[0])+int(span[1])):
		var offset:=j*24
		var variant:=int(records.decode_float(offset+12))
		var scale_factor:=records.decode_float(offset+16)
		var pos:=Vector3(records.decode_float(offset),records.decode_float(offset+8),records.decode_float(offset+4))-center
		var basis:=Basis(Vector3.UP,records.decode_float(offset+20)).scaled(Vector3.ONE*scale_factor)
		var box:=Transform3D(basis,pos)*variant_bounds[variant]
		boxes[variant]=box if buffers[variant].is_empty() else boxes[variant].merge(box)
		buffers[variant].append_array(PackedFloat32Array([basis.x.x,basis.y.x,basis.z.x,pos.x,basis.x.y,basis.y.y,basis.z.y,pos.y,basis.x.z,basis.y.z,basis.z.z,pos.z]))
	result["buffers"]=buffers
	result["boxes"]=boxes
	result["prepare_us"]=Time.get_ticks_usec()-started

func install_cell(key:Vector2i,result:Dictionary):
	var started:=Time.get_ticks_usec()
	var center:=Vector3(key.x*CELL,0,key.y*CELL)
	var n:=Node3D.new();add_child(n);n.position=center
	var groups:Array=[]
	for i in range(5):
		var buffer:PackedFloat32Array=result.buffers[i]
		if buffer.is_empty():continue
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=far_meshes[i]
		mm.instance_count=floori(float(buffer.size())/12.0)
		mm.buffer=buffer
		var bounds:AABB=result.boxes[i]
		mm.custom_aabb=bounds.grow(.05)
		var inst:=MultiMeshInstance3D.new();inst.multimesh=mm;inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;n.add_child(inst)
		groups.append({"node":inst,"variant":i,"tier":-1,"bounds":AABB(bounds.position+center,bounds.size)})
	loaded[key]={"node":n,"groups":groups};built_count+=1
	refresh_cell(key)
	var duration:=Time.get_ticks_usec()-started
	diag_read_us+=int(result.get("read_us",0));diag_read_bytes+=int(result.get("read_bytes",0))
	diag_prepare_us+=int(result.get("prepare_us",0));diag_install_us+=duration;diag_install_peak_us=maxi(diag_install_peak_us,duration);diag_installs+=1
func diagnostic_streaming()->Dictionary:
	var report:Dictionary={"loaded_cells":loaded.size(),"queued_cells":queue.size(),"worker_active":task_id!=-1,"baked_buffers":use_bake,"built_total":built_count,"evicted_total":diag_evictions,"installed_in_window":diag_installs,"prepare_mean_us":float(diag_prepare_us)/maxi(diag_installs,1),"install_mean_us":float(diag_install_us)/maxi(diag_installs,1),"install_peak_us":diag_install_peak_us}
	report.merge({"r1_certificate_enabled":certificate_enabled,"r1_cell_checks":diag_cell_checks,"r1_cell_skips":diag_cell_skips,"r1_group_checks":diag_group_checks,"r1_refresh_calls":diag_refresh_calls,"r1_refresh_peak_us":diag_refresh_peak_us})
	diag_cell_checks=0;diag_cell_skips=0;diag_group_checks=0;diag_refresh_calls=0;diag_refresh_peak_us=0
	report.merge({"baked_read_us":diag_read_us,"baked_read_bytes":diag_read_bytes,"worker_tasks":diag_worker_tasks,"worker_wait_us":diag_worker_wait_us,"worker_roundtrip_us":diag_worker_roundtrip_us,"worker_queue_us":diag_worker_queue_upper_us,"pending_polls":diag_pending_polls,"plan_us":diag_plan_us,"refresh_us":diag_refresh_us,"tier_switches":diag_tier_switches})
	diag_read_us=0;diag_read_bytes=0;diag_worker_tasks=0;diag_worker_wait_us=0;diag_worker_roundtrip_us=0;diag_worker_queue_upper_us=0;diag_pending_polls=0;diag_plan_us=0;diag_refresh_us=0;diag_tier_switches=0
	diag_prepare_us=0;diag_install_us=0;diag_install_peak_us=0;diag_installs=0
	return report
func refresh_cell(key:Vector2i):
	var cell:Dictionary=loaded[key]
	var observer:Vector3=actor.global_position
	var origin:=Vector2(observer.x,observer.z)
	diag_cell_checks+=1
	if certificate_enabled and cell.has("lod_anchor") and LOD_CERT.may_reuse(cell.lod_anchor,origin,cell.lod_radius):
		diag_cell_skips+=1
		return
	var radius:float=INF
	for g:Dictionary in cell.groups:
		diag_group_checks+=1
		var id:int=g.variant;var shrub:bool=id>=3
		var near:float=SHRUB_NEAR if shrub else GRASS_NEAR;var far:float=SHRUB_FAR if shrub else GRASS_FAR
		var d:float=POLICY.range_to_box(observer,g.bounds)
		var previous:int=g.tier
		var tier:int=LOD_CERT.tier(d,previous,near,far)
		if certificate_enabled:radius=minf(radius,LOD_CERT.safe_radius(d,tier,near,far))
		if tier==previous:continue
		diag_tier_switches+=1
		g.node.visible=tier!=2
		if tier!=2:g.node.multimesh.mesh=near_meshes[id] if tier==0 else far_meshes[id]
		g.tier=tier
	# Static baked bounds and fixed LOD thresholds. New installs have no certificate;
	# evictions discard it with the cell. No accumulation of per-step motion error.
	if certificate_enabled:
		cell["lod_anchor"]=origin
		cell["lod_radius"]=radius
	else:
		cell.erase("lod_anchor");cell.erase("lod_radius")
func refresh():
	var started:=Time.get_ticks_usec()
	last_refresh_pos=actor.global_position
	for key:Vector2i in loaded:refresh_cell(key)
	var duration:=Time.get_ticks_usec()-started
	diag_refresh_us+=duration
	diag_refresh_calls+=1
	diag_refresh_peak_us=maxi(diag_refresh_peak_us,duration)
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
				evicted+=1;diag_evictions+=1
				if evicted==2:
					evacuation_pending=true
					break
	if task_id!=-1:
		if not WorkerThreadPool.is_task_completed(task_id):diag_pending_polls+=1;return
		var wait_started:=Time.get_ticks_usec()
		WorkerThreadPool.wait_for_task_completion(task_id)
		diag_worker_wait_us+=Time.get_ticks_usec()-wait_started
		diag_worker_roundtrip_us+=Time.get_ticks_usec()-diag_worker_submitted_us
		diag_worker_queue_upper_us+=maxi(0,int(prepared.get("worker_start_us",diag_worker_submitted_us))-diag_worker_submitted_us)
		diag_worker_tasks+=1
		task_id=-1
		if not loaded.has(preparing_key) and distance_cell(preparing_key)<=LOAD_RADIUS:
			install_cell(preparing_key,prepared)
		prepared={}
	while not queue.is_empty():
		var key:Vector2i=queue.pop_front()
		if loaded.has(key) or distance_cell(key)>LOAD_RADIUS:continue
		preparing_key=key
		diag_worker_submitted_us=Time.get_ticks_usec()
		task_id=WorkerThreadPool.add_task(prepare_cell.bind(key,prepared))
		break

func _exit_tree():
	if task_id!=-1:
		WorkerThreadPool.wait_for_task_completion(task_id)
		task_id=-1
