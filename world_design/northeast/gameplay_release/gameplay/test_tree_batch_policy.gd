extends SceneTree
const T=preload("res://gameplay/tree_batches.gd")
func _initialize():call_deferred("run")
func run():
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=BoxMesh.new();mm.instance_count=3
	var inst:=MultiMeshInstance3D.new();inst.multimesh=mm;root.add_child(inst)
	var a:=Transform3D(Basis.IDENTITY,Vector3(10,2,10));var b:=Transform3D(Basis.IDENTITY,Vector3(20,3,20));var c:=Transform3D(Basis.IDENTITY,Vector3(30,4,30))
	var g1:Dictionary={"tier":2,"transforms":[a,b]};var g2:Dictionary={"tier":1,"transforms":[c]}
	var batch:Dictionary={"node":inst,"groups":[g1,g2]}
	assert(T.apply_batch(batch)==2 and mm.visible_instance_count==2 and T.selected_transforms(batch.groups)==[a,b])
	g1.tier=0;g2.tier=2
	assert(T.apply_batch(batch)==1 and mm.visible_instance_count==1 and T.selected_transforms(batch.groups)==[c])
	g2.tier=0;assert(T.apply_batch(batch)==0 and not inst.visible and mm.instance_count==3)
	g1.tier=2;g2.tier=2;assert(T.apply_batch(batch)==3 and inst.visible and mm.instance_count==3)
	assert(T.key(Vector3(255,0,255),4)==Vector3i(0,0,4) and T.key(Vector3(256,0,256),4)==Vector3i(1,1,4))
	var box:=T.trunk_bounds([a,b,c]);assert(box.has_point(a.origin) and box.has_point(c.origin))
	print("TREE_BATCH_POLICY_PASS persistent_capacity=3 exact_transforms tier_transitions")
	inst.queue_free();await process_frame;quit()
