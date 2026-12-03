extends RefCounted
## Logical orbit is independent of the visual pose. Camera input never writes heading.
const DEADZONE:float=.12
const YAW_PER_SCREEN:float=3.6
const PITCH_PER_SCREEN:float=2.5
const MIN_PITCH:float=-.95
const MAX_PITCH:float=.38
static func analog(raw:Vector2)->Vector2:
	var length:float=minf(raw.length(),1.0)
	if length<=DEADZONE:return Vector2.ZERO
	return raw.normalized()*((length-DEADZONE)/(1.0-DEADZONE))
static func orbit(current:Vector2,delta:Vector2,short_side:float)->Vector2:
	var scale:float=maxf(short_side,1.0)
	return Vector2(wrapf(current.x-delta.x/scale*YAW_PER_SCREEN,-PI,PI),clampf(current.y-delta.y/scale*PITCH_PER_SCREEN,MIN_PITCH,MAX_PITCH))
static func direction(stick:Vector2,yaw:float)->Vector3:
	return Vector3(stick.x,0,stick.y).rotated(Vector3.UP,yaw)
static func follow_yaw(yaw:float,heading:Vector3,rate:float,dt:float)->float:
	return lerp_angle(yaw,atan2(-heading.x,-heading.z),1.0-exp(-rate*dt))
static func signed_contact(ground_y:float,point_y:float)->float:
	return ground_y-point_y+.008
