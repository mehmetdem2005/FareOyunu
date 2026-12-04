extends RefCounted
## Use the collision surface, not nearest heightmap texel. Query instance reused.
const CLEARANCE:float=.006
const PROBE_ABOVE:float=.62
const PROBE_BELOW:float=.75
var ray:=PhysicsRayQueryParameters3D.new()
var query_count:int=0
# P5.0: isolate actual native ray wall time; retain existing ray geometry.
var probes_by_kind:PackedInt64Array=PackedInt64Array([0,0,0,0])
var rays_by_kind:PackedInt64Array=PackedInt64Array([0,0,0,0])
var us_by_kind:PackedInt64Array=PackedInt64Array([0,0,0,0])
var retry_count:int=0
var miss_count:int=0
var invalid_input_count:int=0
var invalid_hit_count:int=0
enum Kind { OTHER, SUPPORT, CORRECTION, FOOTFALL }
# Candidate, opt-in. No persistence across physics ticks, no rounded coordinates.
var exact_reuse_enabled:bool=false
var scope_space:PhysicsDirectSpaceState3D
var scope_hits:Dictionary={}
var exact_reuses:int=0
var saturated_skips:int=0
# Observational only: never return predicted hits to gameplay.
var shadow_predictor:Callable
var shadow_compared:int=0
var shadow_fallback:int=0
var shadow_mismatches:int=0
var shadow_max_height_error:float=0.0
var shadow_max_normal_error:float=0.0
var shadow_us:int=0
func _shadow(point:Vector3,anchor_y:float,actual:Dictionary):
	if not shadow_predictor.is_valid():return
	var start:=Time.get_ticks_usec()
	var predicted:Dictionary=shadow_predictor.call(point,anchor_y)
	shadow_us+=Time.get_ticks_usec()-start
	if predicted.is_empty():
		shadow_fallback+=1
		return
	shadow_compared+=1
	if actual.is_empty() or predicted.rid!=actual.rid:
		shadow_mismatches+=1
		return
	var dh:=absf(predicted.position.y-actual.position.y)
	var dn:float=predicted.normal.distance_to(actual.normal)
	shadow_max_height_error=maxf(shadow_max_height_error,dh)
	shadow_max_normal_error=maxf(shadow_max_normal_error,dn)
	if dh>.0002 or dn>.002:shadow_mismatches+=1
func begin_scope(space:PhysicsDirectSpaceState3D):
	end_scope()
	if exact_reuse_enabled:scope_space=space
func end_scope():
	scope_hits.clear()
	scope_space=null
func diagnostics()->Dictionary:
	return {"kinds":["other","support","correction","footfall"],"probes_total":Array(probes_by_kind),"rays_total":Array(rays_by_kind),"ray_us_total":Array(us_by_kind),"retries_total":retry_count,"misses_total":miss_count,"invalid_inputs_total":invalid_input_count,"invalid_hits_total":invalid_hit_count,"exact_reuses_total":exact_reuses,"saturated_skips_total":saturated_skips,"exact_reuse_enabled":exact_reuse_enabled,"shadow_compared":shadow_compared,"shadow_fallback":shadow_fallback,"shadow_mismatches":shadow_mismatches,"shadow_max_height_error":shadow_max_height_error,"shadow_max_normal_error":shadow_max_normal_error,"shadow_us":shadow_us}
func _cast(space:PhysicsDirectSpaceState3D,kind:int)->Dictionary:
	query_count+=1
	rays_by_kind[kind]+=1
	var started:=Time.get_ticks_usec()
	var hit:=space.intersect_ray(ray)
	us_by_kind[kind]+=Time.get_ticks_usec()-started
	return hit
func _valid_hit(hit:Dictionary)->bool:
	var pos:Vector3=hit.position
	var normal:Vector3=hit.normal
	if not pos.is_finite() or not normal.is_finite():
		invalid_hit_count+=1
		return false
	return normal.y>.18
func configure(exclude_rid:RID):
	end_scope()
	ray.collision_mask=1;ray.exclude=[exclude_rid];ray.collide_with_bodies=true;ray.collide_with_areas=false
func sample(space:PhysicsDirectSpaceState3D,point:Vector3,anchor_y:float,kind:int=Kind.OTHER)->Dictionary:
	kind=clampi(kind,0,3)
	probes_by_kind[kind]+=1
	if not point.is_finite() or not is_finite(anchor_y):
		invalid_input_count+=1
		return {}
	# Anchor ray around physical foot height, not a distant rock top or canopy.
	ray.from=Vector3(point.x,anchor_y+PROBE_ABOVE,point.z)
	ray.to=Vector3(point.x,anchor_y-PROBE_BELOW,point.z)
	# Cache full effective ray endpoints (including both Y values), never a quantized location.
	var key:=Vector4(ray.from.x,ray.from.y,ray.from.z,ray.to.y)
	var use_cache:bool=exact_reuse_enabled and scope_space!=null and space==scope_space
	if use_cache and scope_hits.has(key):
		exact_reuses+=1
		return scope_hits[key].duplicate()
	var result:=_sample_uncached(space,point,kind)
	if shadow_predictor.is_valid():_shadow(point,anchor_y,result)
	if use_cache:scope_hits[key]=result.duplicate()
	return result
func _sample_uncached(space:PhysicsDirectSpaceState3D,point:Vector3,kind:int)->Dictionary:
	var hit:=_cast(space,kind)
	if hit.is_empty():
		# Heightfield rays at exact grid seams can miss one triangle. Retry millimetres away.
		var offset:=Vector3(.007,0,.011)
		ray.from+=offset;ray.to+=offset
		retry_count+=1
		hit=_cast(space,kind)
		if hit.is_empty():
			miss_count+=1
			return {}
		if not _valid_hit(hit):return {}
		var normal:Vector3=hit.normal
		var pos:Vector3=hit.position
		pos.y+=(normal.x*offset.x+normal.z*offset.z)/normal.y
		pos.x=point.x;pos.z=point.z;hit.position=pos
	if not _valid_hit(hit):return {}
	return hit
func support_normal(space:PhysicsDirectSpaceState3D,origin:Vector3,heading:Vector3,floor_normal:Vector3)->Vector3:
	if not floor_normal.is_finite() or floor_normal.length_squared()<.000001:
		floor_normal=Vector3.UP
	if not heading.is_finite() or heading.length_squared()<.000001:return floor_normal
	var forward:=heading.normalized();var right:=forward.cross(Vector3.UP).normalized()
	var offsets:Array[Vector3]=[forward*.22,-forward*.22,right*.14,-right*.14]
	var positions:Array[Vector3]=[]
	for o in offsets:
		var hit:=sample(space,origin+o,origin.y,Kind.SUPPORT)
		if hit.is_empty():return floor_normal
		positions.append(hit.position)
	var f:=positions[0]-positions[1];var r:=positions[2]-positions[3]
	var cross:=r.cross(f)
	if not cross.is_finite() or cross.length_squared()<.000001:return floor_normal
	var n:=cross.normalized()
	# A rock edge or cliff is a discontinuity, not a plane to align to.
	if n.y<cos(deg_to_rad(55.0)) or n.dot(floor_normal)<.88:return floor_normal
	return n
func correction(space:PhysicsDirectSpaceState3D,points:PackedVector3Array,anchor_y:float)->float:
	var required:float=-INF
	for i in range(points.size()):
		var p:Vector3=points[i]
		var hit:=sample(space,p,anchor_y,Kind.CORRECTION)
		if not hit.is_empty():required=maxf(required,float(hit.position.y)-p.y+CLEARANCE)
		# The final result is clamped to .65; further finite samples cannot change it.
		if exact_reuse_enabled and is_finite(required) and required>=.65:
			saturated_skips+=points.size()-i-1
			return .65
	if not is_finite(required):return 0.0
	return clampf(required,-.50,.65)
func minimum_gap(space:PhysicsDirectSpaceState3D,points:PackedVector3Array,anchor_y:float)->float:
	var gap:float=INF
	for p in points:
		var hit:=sample(space,p,anchor_y)
		if not hit.is_empty():gap=minf(gap,p.y-float(hit.position.y))
	return gap
