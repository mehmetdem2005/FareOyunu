extends SceneTree
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	var p=w.player
	for i in range(100):await physics_frame
	assert(p.is_on_floor())
	p.static_contact_cache_enabled=false;p.invalidate_contact_cache()
	var r0:int=p.contact.query_count;var c0:int=p.camera_cast_count
	for i in range(120):await physics_frame
	var old_r:int=p.contact.query_count-r0;var old_c:int=p.camera_cast_count-c0
	p.static_contact_cache_enabled=true;p.invalidate_contact_cache()
	var r1:int=p.contact.query_count;var c1:int=p.camera_cast_count
	for i in range(120):await physics_frame
	var new_r:int=p.contact.query_count-r1;var new_c:int=p.camera_cast_count-c1
	assert(old_r>=2160 and old_c==120)
	print("IDLE_CACHE_COUNTS rays=",old_r," -> ",new_r," camera=",old_c," -> ",new_c)
	assert(new_r<old_r*.15 and new_c<old_c*.15)
	var origin:Vector3=p.global_position;r1=p.contact.query_count;c1=p.camera_cast_count
	p.touch.stick=Vector2(0,-1)
	for i in range(60):await physics_frame
	assert(p.global_position.distance_to(origin)>.5 and p.contact.query_count-r1>600 and p.camera_cast_count-c1>45)
	p.touch.stick=Vector2.ZERO
	for i in range(60):await physics_frame
	p.invalidate_contact_cache();assert(not p.support_cache_valid and not p.pose_cache_valid and not p.camera_cache_valid)
	print("IDLE_CONTACT_CACHE_PASS")
	w.queue_free();await process_frame;quit()
