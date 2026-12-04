extends SceneTree
const GATE=preload("res://geometry_revision.gd")
const CONTACT=preload("res://surface_contact.gd")
const HYBRID=preload("res://hybrid_correction.gd")
var ground:StaticBody3D
var door:StaticBody3D
var gate=GATE.new()
var contact=CONTACT.new()
var hybrid=HYBRID.new()
var api:Terrain3DCollision
var heights:=PackedFloat32Array()
var field:HeightMapShape3D
const N:int=32
var maximum:float=0
var phases:int=0
func _initialize():call_deferred("run")
func run():
	api=Terrain3DCollision.new()
	heights.resize((N+1)*(N+1))
	var rng:=RandomNumberGenerator.new()
	rng.seed=519
	for i in range(heights.size()):heights[i]=rng.randf_range(-.05,.05)
	field=HeightMapShape3D.new()
	field.map_width=N+1
	field.map_depth=N+1
	field.map_data=heights
	ground=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=field
	col.transform=Transform3D(Basis(Vector3.UP,PI*.5),Vector3(N*.5,0,N*.5))
	ground.add_child(col)
	root.add_child(ground)
	door=StaticBody3D.new()
	var dc:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.5,.2,.5)
	dc.shape=box
	door.add_child(dc)
	door.position=Vector3(3.2,.35,3.3)
	root.add_child(door)
	await physics_frame
	await physics_frame
	assert(gate.certify(gate.revision))
	assert(configure(true))
	check("initial",true)
	var token:int=gate.begin_edit()
	door.position=Vector3(7.2,.35,7.3)
	await physics_frame
	await physics_frame
	check("pending_move",false)
	assert(gate.finish_edit(token))
	assert(gate.certify(gate.revision))
	check("stale_after_certify",false)
	assert(configure(true))
	check("moved",true)
	token=gate.begin_edit()
	door.collision_layer=0
	await physics_frame
	await physics_frame
	assert(gate.finish_edit(token))
	assert(gate.certify(gate.revision))
	assert(configure(true))
	check("door_disabled",true)
	token=gate.begin_edit()
	heights[N-3+3*(N+1)]=.23
	field.map_data=heights
	await physics_frame
	await physics_frame
	assert(gate.finish_edit(token))
	assert(gate.certify(gate.revision))
	check("stale_height",false)
	assert(configure(true))
	check("updated_height",true)
	assert(not configure(false))
	check("unknown_coverage",false)
	print("P5_HYBRID_REPORT ",JSON.stringify({"phases":phases,"max_lift_error_m":maximum,"fast":hybrid.fast,"fallback":hybrid.fallback}))
	benchmark()
	adaptive_safety()
	print("P5_HYBRID_PASS")
	api.free()
	ground.queue_free()
	door.queue_free()
	await process_frame
	quit()
func configure(complete:bool)->bool:
	var bounds:Array[AABB]=[]
	if door.collision_layer==1:
		bounds.append(AABB(door.position-Vector3(.25,.1,.25),Vector3(.5,.2,.5)))
	return hybrid.configure(gate,api,heights,N,1.,Vector2.ZERO,bounds,complete)
func check(label:String,allow:bool):
	var space:=ground.get_world_3d().direct_space_state
	var start_fast:int=hybrid.fast
	var start_fallback:int=hybrid.fallback
	# Compare individual points as well as 14-point correction batches,
	# so a maximum from a different point cannot hide a bad prediction.
	var pts:=PackedVector3Array([Vector3(3.2,0,3.3),Vector3(7.2,0,7.3),Vector3(3,0,3.35),Vector3(4.2,0,4.2),Vector3(-.5,0,1.3),Vector3(2.17,0,2.36),Vector3(5.3,0,5.7),Vector3(8.2,0,8.7),Vector3(12.3,0,13.7),Vector3(3.17,0,3.36),Vector3(4.2,0,4.7),Vector3(9.1,0,10.4),Vector3(12.2,0,12.8),Vector3(6.3,0,6.6)])
	for p in pts:
		compare(space,PackedVector3Array([p]))
	compare(space,pts)
	var fast:int=hybrid.fast-start_fast
	var fallback:int=hybrid.fallback-start_fallback
	assert(fallback>0)
	assert((fast>0)==allow)
	phases+=1
	print("P5_HYBRID_PHASE ",label," fast=",fast," fallback=",fallback)
func compare(space:PhysicsDirectSpaceState3D,pts:PackedVector3Array):
	var expected:float=contact.correction(space,pts,0.)
	var actual:float=hybrid.correction(contact,space,pts,0.)
	var error:=absf(expected-actual)
	maximum=maxf(maximum,error)
	assert(error<=.0002,"hybrid correction mismatch")

func benchmark():
	# End-to-end GDScript adapter overhead, including query packing, native
	# invocation, result reduction, fallback calls and diagnostic counters.
	# Same inputs and authoritative physics state, alternating execution order.
	assert(configure(true))
	var space:=ground.get_world_3d().direct_space_state
	var setup_times:Array[float]=[]
	for i in range(9):
		var start:=Time.get_ticks_usec()
		assert(configure(true))
		setup_times.append(float(Time.get_ticks_usec()-start))
	setup_times.sort()
	for target in [0,7,14]:
		hybrid.adaptive_enabled=true
		hybrid.reset_selection()
		var pts:=PackedVector3Array()
		for i in range(14):
			var x:=float(10+i%7)
			var z:=float(10+i/7)
			pts.append(Vector3(x if i<target else x+.27,0,z+.61))
		var expected:float=contact.correction(space,pts,0.)
		var fast_before:int=hybrid.fast
		var fallback_before:int=hybrid.fallback
		var actual:float=hybrid.correction(contact,space,pts,0.)
		assert(absf(expected-actual)<=.0002)
		var fast:int=hybrid.fast-fast_before
		var rejected:int=hybrid.fallback-fallback_before
		assert(fast+rejected==14 and rejected==target,"Unexpected coverage")
		var bypass_before:int=hybrid.bypassed_batches
		var old:Array[float]=[]
		var candidate:Array[float]=[]
		for repeat in range(9):
			var order:Array=["old","hybrid"] if repeat%2==0 else ["hybrid","old"]
			for mode in order:
				var checksum:float=0
				var start:=Time.get_ticks_usec()
				for j in range(1500):
					if mode=="old":checksum+=contact.correction(space,pts,0.)
					else:checksum+=hybrid.correction(contact,space,pts,0.)
				var elapsed:float=float(Time.get_ticks_usec()-start)/1500.
				assert(absf(checksum-expected*1500.)<=.3)
				if mode=="old":old.append(elapsed)
				else:candidate.append(elapsed)
		old.sort()
		candidate.sort()
		if target==14:assert(hybrid.bypassed_batches>bypass_before)
		else:assert(hybrid.bypassed_batches==bypass_before)
		print("P5_HYBRID_ADAPTIVE_COST ",JSON.stringify({"fast":fast,"fallback":rejected,"points":14,"bypassed_batches":hybrid.bypassed_batches-bypass_before,"old_us_per_batch":old[4],"hybrid_us_per_batch":candidate[4],"setup_us":setup_times[4],"speedup":old[4]/candidate[4],"old_samples":old,"hybrid_samples":candidate}))

func adaptive_safety():
	assert(configure(true))
	hybrid.adaptive_enabled=true
	var space:=ground.get_world_3d().direct_space_state
	var blocked_points:=PackedVector3Array()
	var clear_points:=PackedVector3Array()
	for i in range(14):
		blocked_points.append(Vector3(10+i%7,0,10+i/7+.61))
		clear_points.append(Vector3(10+i%7+.27,0,10+i/7+.61))
	compare(space,blocked_points)
	compare(space,blocked_points)
	assert(hybrid.cooldown==8)
	var fast_before:int=hybrid.fast
	for i in range(8):compare(space,clear_points)
	assert(hybrid.fast==fast_before and hybrid.cooldown==0)
	compare(space,clear_points)
	assert(hybrid.fast-fast_before==14,"must reattempt after bounded backoff")
	compare(space,blocked_points)
	compare(space,blocked_points)
	assert(hybrid.cooldown==8)
	var token:int=gate.begin_edit()
	compare(space,clear_points)
	assert(hybrid.cooldown==0,"revocation resets selector")
	assert(gate.finish_edit(token))
	assert(gate.certify(gate.revision))
	assert(configure(true))
	compare(space,clear_points)
	print("P5_HYBRID_ADAPTIVE_PASS")
