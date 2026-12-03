extends RefCounted
const CELL:float=256.0
const NEAR:float=25.0
const MID:float=105.0
const ROOT_RANGE:float=48.0
static func key(pos:Vector3,variant:int)->Vector3i:
	return Vector3i(floori(pos.x/CELL),floori(pos.z/CELL),variant)
static func trunk_bounds(transforms:Array)->AABB:
	var bounds:=AABB(transforms[0].origin,Vector3.ZERO)
	for tx:Transform3D in transforms:bounds=bounds.expand(tx.origin)
	return bounds.grow(.5)
static func selected_transforms(groups:Array)->Array[Transform3D]:
	var out:Array[Transform3D]=[]
	for group:Dictionary in groups:
		if group.tier!=2 or group.get("static_active",false):continue
		for tx:Transform3D in group.transforms:out.append(tx)
	return out
static func apply_batch(batch:Dictionary)->int:
	var mm:MultiMesh=batch.node.multimesh
	var active:=selected_transforms(batch.groups)
	assert(active.size()<=mm.instance_count)
	for i in range(active.size()):mm.set_instance_transform(i,active[i])
	mm.visible_instance_count=active.size();batch.node.visible=not active.is_empty()
	return active.size()
