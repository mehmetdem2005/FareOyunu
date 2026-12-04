extends SceneTree
const CONTACT=preload("res://gameplay/surface_contact.gd")
func _initialize():call_deferred("run")
func run():
	var world:=Node3D.new()
	root.add_child(world)
	var body:=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(10,1,10)
	col.shape=shape
	body.add_child(col)
	world.add_child(body)
	body.position.y=-.5
	await physics_frame
	await physics_frame
	var space:=world.get_world_3d().direct_space_state
	var contact=CONTACT.new()
	contact.configure(RID())
	var hit:Dictionary=contact.sample(space,Vector3.ZERO,0.0)
	assert(not hit.is_empty() and absf(hit.position.y)<.001)
	assert(contact.support_normal(space,Vector3.ZERO,Vector3.FORWARD,Vector3.UP).dot(Vector3.UP)>.999)
	var points:=PackedVector3Array([Vector3(0,.1,0),Vector3(.2,-.1,0)])
	assert(absf(contact.correction(space,points,0.0)-.106)<.001)
	assert(not contact.sample(space,Vector3.ZERO,0.0,CONTACT.Kind.FOOTFALL).is_empty())
	assert(contact.sample(space,Vector3(100,0,100),0.0).is_empty())
	assert(contact.sample(space,Vector3(NAN,0,0),0.0).is_empty())
	assert(contact.support_normal(space,Vector3.ZERO,Vector3(NAN,0,0),Vector3.UP)==Vector3.UP)
	var d:Dictionary=contact.diagnostics()
	assert(d.probes_total==[3,4,2,1],str(d))
	assert(d.rays_total==[3,4,2,1],str(d))
	assert(d.retries_total==1 and d.misses_total==1 and d.invalid_inputs_total==1,str(d))
	assert(contact.query_count==10)
	print("P5_CONTACT_PROBE_PASS ",JSON.stringify(d))
	world.queue_free()
	await process_frame
	quit()
