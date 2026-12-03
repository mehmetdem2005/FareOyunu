extends SceneTree
const M=preload("res://gameplay/mouse_physics.gd")
const DT:float=1.0/60.0
func _initialize():call_deferred("run")
func box(parent:Node3D,pos:Vector3,size:Vector3,angle:float=0.0)->StaticBody3D:
	var b:=StaticBody3D.new();var c:=CollisionShape3D.new();var s:=BoxShape3D.new()
	s.size=size;c.shape=s;b.add_child(c);parent.add_child(b);b.position=pos;b.rotation.z=angle
	return b
func run():
	var w:=Node3D.new();root.add_child(w)
	box(w,Vector3(0,-.5,0),Vector3(20,1,20))
	box(w,Vector3(4,1,0),Vector3(.3,2,5))
	var body:=CharacterBody3D.new();var col:=CollisionShape3D.new();var cap:=CapsuleShape3D.new()
	cap.radius=.22;cap.height=.58;col.shape=cap;col.position.y=.32;body.add_child(col);w.add_child(body)
	var motor=M.new();motor.configure(body)
	body.position=Vector3(0,5,0)
	await physics_frame
	var start_y:float=body.position.y
	for i in range(20):
		await physics_frame;motor.step(body,Vector3.ZERO,false,DT)
	assert(absf(body.velocity.y+6.0)<.01)
	assert(absf(start_y-body.position.y-1.05)<.08)
	var impact:float=0.0
	for i in range(100):
		await physics_frame;motor.step(body,Vector3.ZERO,false,DT)
		if motor.landed:impact=motor.landing_speed;break
	assert(body.is_on_floor() and impact>10.0 and absf(body.position.y)<.09)
	var ground_y:float=body.position.y
	await physics_frame;motor.step(body,Vector3.ZERO,true,DT)
	assert(not body.is_on_floor() and body.velocity.y>3.9)
	var apex:float=body.position.y
	for i in range(40):
		await physics_frame;motor.step(body,Vector3.ZERO,i==5,DT)
		apex=maxf(apex,body.position.y)
	assert(apex-ground_y>.40 and apex-ground_y<.52 and body.is_on_floor())
	for i in range(80):
		await physics_frame;motor.step(body,Vector3(5,0,0),false,DT)
	assert(body.position.x>3.0 and body.position.x<3.68 and body.is_on_wall())
	# An external impulse changes velocity by J/m, then airborne momentum is retained.
	body.position=Vector3(-3,3,0);body.velocity=Vector3.ZERO
	await physics_frame;motor.step(body,Vector3.ZERO,false,DT)
	motor.impulse(Vector3(0,0,motor.mass_kg*3.0))
	for i in range(10):
		await physics_frame;motor.step(body,Vector3.ZERO,false,DT)
	assert(absf(body.velocity.z-3.0)<.01 and body.position.z>.45)
	# Walkable 30 degree ramp; gravity remains world-down and idle does not slide.
	box(w,Vector3(30,0,0),Vector3(16,1,8),deg_to_rad(30.0))
	body.position=Vector3(29,3,0);body.velocity=Vector3.ZERO
	for i in range(100):
		await physics_frame;motor.step(body,Vector3.ZERO,false,DT)
	assert(body.is_on_floor() and absf(rad_to_deg(body.get_floor_normal().angle_to(Vector3.UP))-30.0)<1.0)
	var p:Vector3=body.position
	for i in range(30):
		await physics_frame;motor.step(body,Vector3.ZERO,false,DT)
	assert(body.position.distance_to(p)<.05)
	for i in range(60):
		await physics_frame;motor.step(body,Vector3(5,0,0),false,DT)
	assert(body.is_on_floor() and body.position.y-p.y>1.6 and body.position.x-p.x>3.0)
	print("PHYSICS_MOTOR_PASS gravity=18 fall_impact=",impact," jump_height=",apex-ground_y," ramp_gain=",body.position.y-p.y," wall_stop momentum impulse slope_idle")
	w.queue_free();await process_frame;quit()
