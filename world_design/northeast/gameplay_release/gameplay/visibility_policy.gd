extends RefCounted
const TERRAIN_FAR:float=1850.0
const TREE_NEAR:float=48.0
const TREE_MID:float=150.0
const ROCK_NEAR:float=75.0
const ROCK_FAR:float=450.0
const HYSTERESIS:float=8.0
static func range_to_box(observer:Vector3,bounds:AABB)->float:
	var dx:float=maxf(maxf(bounds.position.x-observer.x,observer.x-bounds.end.x),0.0)
	var dz:float=maxf(maxf(bounds.position.z-observer.z,observer.z-bounds.end.z),0.0)
	return Vector2(dx,dz).length()
static func tier(distance:float,previous:int,near:float,mid:float,far:float)->int:
	if previous==0 and distance<near+HYSTERESIS:return 0
	if previous==1 and distance>=near-HYSTERESIS and distance<mid+HYSTERESIS:return 1
	if previous==2 and distance>=mid-HYSTERESIS and distance<far+HYSTERESIS:return 2
	if previous==3 and distance>=far-HYSTERESIS:return 3
	if distance<near:return 0
	if distance<mid:return 1
	if distance<far:return 2
	return 3
