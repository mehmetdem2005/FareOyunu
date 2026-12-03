extends SceneTree
func _initialize():call_deferred('run')
var total_vertices:int=0
var poses:int=0
var global_body:float=INF
var global_all:float=INF
func check(p,label:String):
	var m:MeshInstance3D=p.model.find_children('*','MeshInstance3D',true,false)[0];var rig:Skeleton3D=p.rig
	var a=m.mesh.surface_get_arrays(0);var verts:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var bones:PackedInt32Array=a[Mesh.ARRAY_BONES];var weights:PackedFloat32Array=a[Mesh.ARRAY_WEIGHTS];var sk:Skin=m.skin
	var ts:Array[Transform3D]=[]
	for i in range(sk.get_bind_count()):
		var b:int=sk.get_bind_bone(i)
		if b<0:b=rig.find_bone(sk.get_bind_name(i))
		ts.append(rig.get_bone_global_pose(b)*sk.get_bind_pose(i))
	var minv:float=INF;var min_body:float=INF;var min_p:Vector3;var low_body:Vector3
	for i in range(0,verts.size(),2):
		total_vertices+=1
		var v:Vector3=verts[i];var q:=Vector3.ZERO
		for j in range(4):
			var k:int=i*4+j;q+=(ts[bones[k]]*v)*weights[k]
		var wp:Vector3=rig.global_transform*q;var hit:Dictionary=p.contact.sample(p.get_world_3d().direct_space_state,wp,p.global_position.y)
		if not hit.is_empty():
			var gap:float=wp.y-hit.position.y
			if gap<minv:minv=gap;min_p=v
			if absf(v.x)<.22 and v.z>-.26 and v.z<.43 and gap<min_body:min_body=gap;low_body=v
	poses+=1;global_body=minf(global_body,min_body);global_all=minf(global_all,minv)
	assert(min_body>-.025 and is_finite(min_body))
	print('SKIN ',label,' all=',minv,' body=',min_body,' low=',low_body,' lowall=',min_p,' pos=',p.global_position,' lift=',p.visual_lift)
func run():
	var w=load('res://gameplay/Survival.tscn').instantiate();root.add_child(w)
	for i in range(40):await physics_frame
	var p=w.player;var data=w.terrain.data
	p.move_speed=5.0;p.run_speed=10.0 # deliberate physics stress speed
	for loc:Vector3 in [Vector3(650,0,810),Vector3(670,0,896),Vector3(915,0,300)]:
		loc.y=data.get_height(loc)+.20;p.global_position=loc;p.velocity=Vector3.ZERO;p.camera_ready=false;p.motor.reset();p.touch.stick=Vector2.ZERO
		for i in range(30):await physics_frame
		check(p,'rest')
		for dir in [Vector2(0,-1),Vector2(1,0),Vector2(0,1),Vector2(-1,0)]:
			p.touch.stick=dir;p.touch.sprint=true
			for i in range(25):await physics_frame
			if p.is_on_floor():check(p,'run')
	assert(poses==15 and total_vertices==166485)
	print("SKIN_CONTACT_PASS poses=",poses," vertices=",total_vertices," min_body_gap=",global_body," min_all_gap=",global_all)
	w.queue_free();await process_frame;quit()
