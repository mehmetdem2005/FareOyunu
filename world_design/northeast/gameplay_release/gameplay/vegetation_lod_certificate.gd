extends RefCounted
## Exact same hysteresis as the baseline, plus a conservative horizontal-motion certificate.
const ROUNDING_GUARD:float=0.01
static func tier(d:float,previous:int,near:float,far:float)->int:
	var result:int=0 if d<near else (1 if d<far else 2)
	if previous==0 and d<near+3:result=0
	elif previous==1 and d>=near-3 and d<far+3:result=1
	elif previous==2 and d>=far-3:result=2
	return result
static func safe_radius(d:float,current:int,near:float,far:float)->float:
	if not is_finite(d):return 0.0
	var margin:float=0.0
	match current:
		0:margin=near+3-d
		1:margin=minf(d-(near-3),far+3-d)
		2:margin=d-(far-3)
	return maxf(0.0,margin-ROUNDING_GUARD)
static func may_reuse(anchor:Vector2,position:Vector2,radius:float)->bool:
	return anchor.is_finite() and position.is_finite() and is_finite(radius) and radius>0.0 and position.distance_squared_to(anchor)<radius*radius
