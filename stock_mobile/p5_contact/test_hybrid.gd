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
