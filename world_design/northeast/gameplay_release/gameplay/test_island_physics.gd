extends SceneTree
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(45):await physics_frame
	var p=w.player
	assert(p.is_on_floor())
	var origin:Vector3=p.global_position
	p.touch.jump=true
	var apex:float=origin.y
	var left_floor:bool=false
	for i in range(60):
		await physics_frame
		left_floor=left_floor or not p.is_on_floor()
		apex=maxf(apex,p.global_position.y)
	assert(left_floor and apex-origin.y>.35 and apex-origin.y<.65 and p.is_on_floor())
	p.global_position=origin+Vector3.UP*4.0;p.velocity=Vector3.ZERO
	var fell:bool=false;var impact:float=0.0
	for i in range(110):
		await physics_frame
		fell=fell or p.velocity.y< -5.0
		if p.motor.landed:impact=maxf(impact,p.motor.landing_speed)
	assert(fell and impact>8.0 and p.is_on_floor())
	assert(absf(p.measured_paw_gap())<.06)
	print("ISLAND_PHYSICS_PASS jump=",apex-origin.y," impact=",impact," paw_gap=",p.measured_paw_gap())
	w.queue_free();await process_frame;quit()
