extends SceneTree
const CONTACT=preload("res://gameplay/surface_contact.gd")
func _initialize():call_deferred("run")
func make_box(w:Node3D,pos:Vector3,angle:float)->StaticBody3D:
	var b:=StaticBody3D.new()
	var c:=CollisionShape3D.new()
	var s:=BoxShape3D.new()
	s.size=Vector3(8,1,8)
	c.shape=s
	b.add_child(c)
	w.add_child(b)
	b.position=pos
	b.rotation.z=angle
	return b
func run():
	var w:=Node3D.new()
	root.add_child(w)
	var flat:=make_box(w,Vector3(0,-.5,0),0)
	make_box(w,Vector3(15,-.5,0),.35)
	await physics_frame
	await physics_frame
	var space:=w.get_world_3d().direct_space_state
	var old=CONTACT.new()
	var candidate=CONTACT.new()
	old.configure(RID())
	candidate.configure(RID())
	candidate.exact_reuse_enabled=true
	var rng:=RandomNumberGenerator.new()
	rng.seed=41057
	var pairs:int=0
	var max_error:float=0.0
	var start_old:=Time.get_ticks_usec()
	var old_lifts:Array[float]=[]
	var point_sets:Array[PackedVector3Array]=[]
	# Ordinary distinct points, deliberately duplicate vertical lines, slope, misses, saturation.
	for i in range(1200):
		var x:float=[0.0,15.0,40.0][i%3]+rng.randf_range(-1,1)
		var z:=rng.randf_range(-1,1)
		var p:=PackedVector3Array()
		for j in range(14):
			var dx:=rng.randf_range(-.2,.2)
			var dz:=rng.randf_range(-.2,.2)
			var y:=rng.randf_range(-.2,.2)
			if i%4==0 and j>0:
				dx=p[0].x-x
				dz=p[0].z-z
			if i%5==0 and j==0:y=-1.2
			p.append(Vector3(x+dx,y,z+dz))
		point_sets.append(p)
		old_lifts.append(old.correction(space,p,0))
	var old_us:=Time.get_ticks_usec()-start_old
	var start_new:=Time.get_ticks_usec()
	for i in range(point_sets.size()):
		candidate.begin_scope(space)
		var lift:float=candidate.correction(space,point_sets[i],0)
		candidate.end_scope()
		max_error=maxf(max_error,absf(lift-old_lifts[i]))
		pairs+=1
	var new_us:=Time.get_ticks_usec()-start_new
	assert(pairs==1200 and max_error<.000001)
	assert(candidate.exact_reuses>0 and candidate.saturated_skips>0)
	assert(candidate.query_count<old.query_count)
	# Cache keys must distinguish shifted ray bounds, and return copies.
	candidate.begin_scope(space)
	var a:Dictionary=candidate.sample(space,Vector3.ZERO,0)
	assert(not a.is_empty())
	a.position=Vector3(0,999,0)
	var b:Dictionary=candidate.sample(space,Vector3(0,2,0),0)
	assert(absf(b.position.y)<.001)
	assert(candidate.sample(space,Vector3.ZERO,2).is_empty())
	candidate.end_scope()
	# No reuse across a scope or after geometry mutation.
	flat.position.y=-.25
	await physics_frame
	await physics_frame
	candidate.begin_scope(space)
	var moved:Dictionary=candidate.sample(space,Vector3.ZERO,0)
	assert(absf(moved.position.y-.25)<.001)
	candidate.end_scope()
	print("P5_EXACT_REUSE_PASS pairs=",pairs," max_lift_error=",max_error," old_rays=",old.query_count," new_rays=",candidate.query_count," reuses=",candidate.exact_reuses," saturated_skips=",candidate.saturated_skips," fixture_old_us=",old_us," fixture_new_us=",new_us)
	w.queue_free()
	await process_frame
	quit()
