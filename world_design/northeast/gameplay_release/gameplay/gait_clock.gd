extends RefCounted
## R39 MouseRig measured at 241 phase samples, actual toe tip positions.
const STRIDE:float=0.101958295
const CLIP_LENGTH:float=1.041666627
const WALK_HZ:float=2.2
const RUN_HZ:float=4.0
const CONTACTS:Array[float]=[0.054166667,0.512500000,0.575000000,0.958333333]
const PAWS:Array[int]=[3,0,1,2]
var phase:float=0.0
var traveled:float=0.0
var last_events:Array[int]=[]
func advance_distance(distance:float)->Array[int]:
	last_events.clear()
	if distance<=0.0:return last_events
	var next:float=phase+distance/STRIDE
	for cycle in range(floori(phase),floori(next)+1):
		for i in range(CONTACTS.size()):
			var t:float=cycle+CONTACTS[i]
			if t>phase and t<=next:last_events.append(PAWS[i])
	phase=fposmod(next,1.0);traveled+=distance
	return last_events
func reset():
	phase=0.0;traveled=0.0;last_events.clear()
static func surface_distance(delta:Vector3,normal:Vector3)->float:
	# Ignore vertical depenetration jitter; reconstruct distance along support plane.
	var dy:float=-(delta.x*normal.x+delta.z*normal.z)/maxf(normal.y,.2)
	return Vector3(delta.x,dy,delta.z).length()
