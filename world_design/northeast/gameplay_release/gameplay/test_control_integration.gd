extends SceneTree
const C=preload("res://gameplay/control_policy.gd")
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(45):await physics_frame
	var p=w.player
	assert(p.paw_indices.size()==4)
	var ui:Control=p.touch
	var y:float=p.yaw
	ui.stick=Vector2(1,0)
	for i in range(35):await physics_frame
	assert(absf(wrapf(p.yaw-y,-PI,PI))<.01)
	var intended:Vector3=C.direction(Vector2(1,0),y)
	assert(p.heading.dot(intended)>.99)
	var old_heading:Vector3=p.heading
	ui.stick=Vector2.ZERO
	ui.look_delta=Vector2(80,0)
	for i in range(45):await physics_frame
	assert(p.heading.dot(old_heading)>.999 and p.manual_orbit)
	var orbit_y:float=p.yaw
	for i in range(120):await physics_frame
	assert(absf(wrapf(p.yaw-orbit_y,-PI,PI))<.001)
	ui.stick=Vector2(0,-1)
	ui.look_delta=Vector2(-70,35)
	for i in range(30):await physics_frame
	assert(p.heading.dot(C.direction(Vector2(0,-1),p.yaw))>.99)
	ui.stick=Vector2.ZERO
	for i in range(25):await physics_frame
	assert(p.is_on_floor())
	var gap:float=p.measured_paw_gap()
	assert(gap>-.04 and gap<.055)
	ui.recenter=true
	for i in range(100):await physics_frame
	assert(not p.manual_orbit and absf(wrapf(p.yaw-atan2(-p.heading.x,-p.heading.z),-PI,PI))<.03)
	print("CONTROL_INTEGRATION_PASS yaw_hold manual_orbit simultaneous_swipe recenter paw_gap=",gap)
	w.queue_free();await process_frame;quit()
