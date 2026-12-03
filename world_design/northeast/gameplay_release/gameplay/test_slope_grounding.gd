extends SceneTree
const POSE=preload("res://gameplay/slope_pose.gd")
func _initialize():call_deferred("run")
func run():
	var w=load("res://gameplay/Survival.tscn").instantiate();root.add_child(w)
	for i in range(30):await physics_frame
	var p=w.player;var data=w.terrain.data
	assert(w.tree_count==400 and w.rock_count==932 and w.grounded_tree_groups==359)
	var roots:int=0;var max_root_top:=0.0;var min_root_bottom:=0.0
	for g in w.groups:
		if not g.has("roots"):continue
		var m:MeshInstance3D=g.roots
		assert(m.mesh.get_surface_count()==1 and m.mesh.surface_get_material(0).resource_name=="Root")
		assert(g.near.multimesh.mesh.get_surface_count()==4 and g.far.multimesh.mesh.get_surface_count()==2)
		var a:=m.mesh.surface_get_arrays(0)
		for v:Vector3 in a[Mesh.ARRAY_VERTEX]:
			var q:Vector3=m.position+v;var dy:float=q.y-data.get_height(q);assert(is_finite(dy));max_root_top=maxf(max_root_top,dy);min_root_bottom=minf(min_root_bottom,dy);roots+=1
	assert(roots==150000 and min_root_bottom<-.5 and max_root_top<1.2)
	var selected:=Vector3.ZERO;var best:=100.0
	for z in range(740,900,4):
		for x in range(570,740,4):
			var q:=Vector3(x,0,z);var n:Vector3=data.get_normal(q);var h:float=data.get_height(q)
			if not is_finite(h) or h<10 or n.y<.85 or n.y>.96 or w.overlaps_root(q,5):continue
			var err:=absf(rad_to_deg(n.angle_to(Vector3.UP))-24.0)
			if err<best:selected=Vector3(x,h,z);best=err
	assert(selected!=Vector3.ZERO)
	var n:Vector3=data.get_normal(selected);var uphill:=Vector3(-n.x,0,-n.z).normalized();var lateral:=uphill.cross(Vector3.UP).normalized()
	print("ROOT_FIT_PASS vertices=",roots," ground_relative_y=",Vector2(min_root_bottom,max_root_top)," relocated_rocks=",w.relocated_rocks," test_slope=",rad_to_deg(n.angle_to(Vector3.UP))," point=",selected)
	for direction:Vector3 in [uphill,-uphill,lateral,-lateral]:
		p.touch.stick=Vector2.ZERO;p.global_position=selected+Vector3.UP*.12;p.velocity=Vector3.ZERO;p.heading=direction;p.orbit_yaw=0;p.manual_hold=0;p.last_cam=Vector3.ZERO;p.camera_ready=false
		for i in range(35):await physics_frame
		var start:Vector3=p.global_position
		p.touch.stick=Vector2(0,-1)
		var min_clear:=10.0;var max_tilt_error:=0.0;var min_cam_clear:=10.0
		for i in range(60):
			await physics_frame
			if i>15:
				assert(p.is_on_floor())
				max_tilt_error=maxf(max_tilt_error,rad_to_deg(p.model.basis.y.angle_to(p.get_floor_normal())))
				for x in [-.20,0.0,.20]:
					for z in [-.36,0.0,.36]:
						var q:Vector3=p.model.global_transform*Vector3(x,0,z);min_clear=minf(min_clear,q.y-data.get_height(q))
				min_cam_clear=minf(min_cam_clear,p.cam.global_position.y-data.get_height(p.cam.global_position))
		p.touch.stick=Vector2.ZERO
		var displacement:Vector3=p.global_position-start
		var cam_follow_error:float=rad_to_deg(p.follow_basis.y.angle_to(Vector3.UP.slerp(p.model.basis.y,p.camera_body_influence).normalized()))
		print("SLOPE direction=",direction," traveled=",displacement.length()," delta_y=",displacement.y," pose_error=",max_tilt_error," body_clear=",min_clear," camera_clear=",min_cam_clear," camera_follow_error=",cam_follow_error)
		assert(displacement.dot(direction)>2.5 and max_tilt_error<18.0 and min_clear>-.015 and min_cam_clear>.12 and cam_follow_error<12)
	var steep:=Vector3(915,0,300);steep.y=data.get_height(steep)
	var steep_n:Vector3=data.get_normal(steep);var steep_dir:=Vector3(-steep_n.x,0,-steep_n.z).normalized()
	p.touch.stick=Vector2.ZERO;p.global_position=steep+Vector3.UP*.12;p.velocity=Vector3.ZERO;p.heading=steep_dir;p.orbit_yaw=0;p.last_cam=Vector3.ZERO;p.camera_ready=false
	for i in range(35):await physics_frame
	var before:Vector3=p.global_position;p.touch.stick=Vector2(0,-1)
	for i in range(60):await physics_frame
	p.touch.stick=Vector2.ZERO
	var delta:Vector3=p.global_position-before
	print("STEEP_UPHILL slope=",rad_to_deg(steep_n.angle_to(Vector3.UP))," travel=",delta.length()," gain=",delta.y," floor=",p.is_on_floor())
	assert(p.is_on_floor() and delta.y>1.5 and delta.dot(steep_dir)>2.5)
	print("SLOPE_GROUNDING_PASS")
	w.queue_free();await process_frame;quit()
