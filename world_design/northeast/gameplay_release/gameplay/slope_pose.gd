extends RefCounted
## A right-handed frame with Godot's -Z forward; never mix Euler yaw and pitch.
static func frame(forward:Vector3,up:Vector3)->Basis:
	var n:=up.normalized()
	var f:=forward.slide(n)
	if f.length_squared()<0.000001:
		f=Vector3.FORWARD.slide(n)
		if f.length_squared()<0.000001:f=Vector3.RIGHT.slide(n)
	f=f.normalized()
	var r:=f.cross(n).normalized()
	return Basis(r,n,-f).orthonormalized()
static func smooth_frame(current:Basis,target:Basis,rate:float,dt:float)->Basis:
	return Basis(current.get_rotation_quaternion().slerp(target.get_rotation_quaternion(),1.0-exp(-rate*dt))).orthonormalized()
static func horizontal(v:Vector3)->Vector3:
	return Vector3(v.x,0,v.z).normalized()
static func clearance(data,origin:Vector3,pose:Basis)->float:
	# Model rest bounds: 1 m long, 0.576 m wide; support samples stay under the body.
	var lift:=0.0
	for x in [-.20,0.0,.20]:
		for z in [-.36,0.0,.36]:
			var p:=origin+pose*Vector3(x,0,z)
			var h:float=data.get_height(p)
			if is_finite(h):lift=maxf(lift,h-p.y)
	return clampf(lift+.025,0.025,.40)
