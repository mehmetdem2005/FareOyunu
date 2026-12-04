extends SceneTree
const GATE=preload("res://gameplay/geometry_revision.gd")
const CONTACT=preload("res://gameplay/surface_contact.gd")
func _initialize():call_deferred("run")
func box(w:Node3D,pos:Vector3,size:Vector3)->StaticBody3D:
	var b:=StaticBody3D.new()
	var c:=CollisionShape3D.new()
	var s:=BoxShape3D.new()
	s.size=size
	c.shape=s
	b.add_child(c)
	w.add_child(b)
	b.position=pos
	return b
func run():
	var gate=GATE.new()
	assert(not gate.allows_reuse())
	assert(gate.certify(0))
	var w:=Node3D.new()
	root.add_child(w)
	var floor_body:=box(w,Vector3(0,-.5,0),Vector3(8,1,8))
	var door:=box(w,Vector3(0,.15,0),Vector3(1,.3,1))
	var contact=CONTACT.new()
	contact.configure(RID())
	contact.exact_reuse_enabled=true
	gate.invalidated.connect(contact.end_scope)
	await physics_frame
	await physics_frame
	var space:=w.get_world_3d().direct_space_state
	contact.begin_scope(space)
	var closed:Dictionary=contact.sample(space,Vector3.ZERO,0)
	assert(closed.collider==door and absf(closed.position.y-.3)<.001)
	var r:int=gate.revision
	var a:int=gate.begin_edit()
	assert(not gate.allows_reuse() and contact.scope_hits.is_empty())
	var b:int=gate.begin_edit()
	assert(not gate.certify(r) and not gate.certify(gate.revision))
	door.position.x=3
	await physics_frame
	await physics_frame
	var opened:Dictionary=contact.sample(space,Vector3.ZERO,0)
	assert(opened.collider==floor_body and absf(opened.position.y)<.001)
	assert(gate.finish_edit(a) and not gate.finish_edit(a))
	assert(not gate.certify(gate.revision))
	assert(gate.finish_edit(b))
	assert(not gate.allows_reuse())
	assert(not gate.certify(r))
	assert(gate.certify(gate.revision))
	contact.begin_scope(space)
	var before:Dictionary=contact.sample(space,Vector3.ZERO,0)
	assert(before.collider==floor_body)
	gate.revoke()
	assert(not gate.allows_reuse() and contact.scope_hits.is_empty())
	door.position.x=0
	await physics_frame
	await physics_frame
	var restored:Dictionary=contact.sample(space,Vector3.ZERO,0)
	assert(restored.collider==door)
	assert(gate.certify(gate.revision))
	var stale:int=gate.revision
	var c:int=gate.begin_edit()
	door.collision_layer=0
	await physics_frame
	await physics_frame
	assert(contact.sample(space,Vector3.ZERO,0).collider==floor_body)
	assert(gate.finish_edit(c) and not gate.certify(stale))
	assert(gate.certify(gate.revision))
	print("P5_GEOMETRY_GATE_PASS ",JSON.stringify(gate.diagnostics()))
	w.queue_free()
	await process_frame
	quit()
