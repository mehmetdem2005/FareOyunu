extends RefCounted
## Use the collision surface, not nearest heightmap texel. Query instance reused.
const CLEARANCE:float=.006
const PROBE_ABOVE:float=.62
const PROBE_BELOW:float=.75
var ray:=PhysicsRayQueryParameters3D.new()
var query_count:int=0
func configure(exclude_rid:RID):
	ray.collision_mask=1;ray.exclude=[exclude_rid];ray.collide_with_bodies=true;ray.collide_with_areas=false
func sample(space:PhysicsDirectSpaceState3D,point:Vector3,anchor_y:float)->Dictionary:
	# Anchor ray around physical foot height, not a distant rock top or canopy.
	ray.from=Vector3(point.x,anchor_y+PROBE_ABOVE,point.z)
	ray.to=Vector3(point.x,anchor_y-PROBE_BELOW,point.z)
	query_count+=1
	var hit:=space.intersect_ray(ray)
	if hit.is_empty():
		# Heightfield rays at exact grid seams can miss one triangle. Retry millimetres away.
		var offset:=Vector3(.007,0,.011)
		ray.from+=offset;ray.to+=offset;query_count+=1
		hit=space.intersect_ray(ray)
		if hit.is_empty():return {}
		var normal:Vector3=hit.normal
		if normal.y<=.18:return {}
		var pos:Vector3=hit.position
		pos.y+=(normal.x*offset.x+normal.z*offset.z)/normal.y
		pos.x=point.x;pos.z=point.z;hit.position=pos
	if hit.normal.y<=.18:return {}
	return hit
func support_normal(space:PhysicsDirectSpaceState3D,origin:Vector3,heading:Vector3,floor_normal:Vector3)->Vector3:
	var forward:=heading.normalized();var right:=forward.cross(Vector3.UP).normalized()
	var offsets:Array[Vector3]=[forward*.22,-forward*.22,right*.14,-right*.14]
	var positions:Array[Vector3]=[]
	for o in offsets:
		var hit:=sample(space,origin+o,origin.y)
		if hit.is_empty():return floor_normal
		positions.append(hit.position)
	var f:=positions[0]-positions[1];var r:=positions[2]-positions[3]
	var n:=r.cross(f).normalized()
	# A rock edge or cliff is a discontinuity, not a plane to align to.
	if n.y<cos(deg_to_rad(55.0)) or n.dot(floor_normal)<.88:return floor_normal
	return n
func correction(space:PhysicsDirectSpaceState3D,points:PackedVector3Array,anchor_y:float)->float:
	var required:float=-INF
	for p in points:
		var hit:=sample(space,p,anchor_y)
		if not hit.is_empty():required=maxf(required,float(hit.position.y)-p.y+CLEARANCE)
	if not is_finite(required):return 0.0
	return clampf(required,-.50,.65)
func minimum_gap(space:PhysicsDirectSpaceState3D,points:PackedVector3Array,anchor_y:float)->float:
	var gap:float=INF
	for p in points:
		var hit:=sample(space,p,anchor_y)
		if not hit.is_empty():gap=minf(gap,p.y-float(hit.position.y))
	return gap
