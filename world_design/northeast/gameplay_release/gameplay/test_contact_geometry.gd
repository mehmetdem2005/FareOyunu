extends SceneTree
const ROCK=preload("res://gameplay/rock_geometry.gd")
const CONTACT=preload("res://gameplay/surface_contact.gd")
const MOTOR=preload("res://gameplay/mouse_physics.gd")
func _initialize():call_deferred("run")
static func top_at(mesh:Mesh,tx:Transform3D,xz:Vector2)->float:
	var faces:PackedVector3Array=mesh.get_faces()
	var top:float=-INF
	for i in range(0,faces.size(),3):
		var a:Vector3=tx*faces[i];var b:Vector3=tx*faces[i+1];var c:Vector3=tx*faces[i+2]
		var u:=Vector2(b.x-a.x,b.z-a.z);var v:=Vector2(c.x-a.x,c.z-a.z);var q:=xz-Vector2(a.x,a.z)
		var det:float=u.cross(v)
		if absf(det)<.0000001:continue
		var s:float=q.cross(v)/det;var t:float=u.cross(q)/det
		if s>=-.00001 and t>=-.00001 and s+t<=1.00001:top=maxf(top,a.y+s*(b.y-a.y)+t*(c.y-a.y))
	return top
func box(parent:Node3D,pos:Vector3,angle:float)->StaticBody3D:
	var b:=StaticBody3D.new();var c:=CollisionShape3D.new();var s:=BoxShape3D.new();s.size=Vector3(8,1,8);c.shape=s;b.add_child(c);parent.add_child(b);b.position=pos;b.rotation.z=angle;return b
func run():
	var w:=Node3D.new();root.add_child(w)
	var meshes:Array[Mesh]=[];var transforms:Array[Transform3D]=[];var bodies:Array[StaticBody3D]=[]
	for i in range(6):
		var mesh:Mesh=ROCK.make(i);var shape:=ROCK.collision_for(mesh)
		for j in range(3):
			var sc:float=[.30,1.2,4.3][j];var tx:=Transform3D(Basis(Vector3.UP,.83*float(i+j)).scaled(Vector3.ONE*sc),Vector3(i*18,2,j*18))
			meshes.append(mesh);transforms.append(tx);bodies.append(ROCK.add_instance(w,shape,tx))
	box(w,Vector3(-20,-.5,0),0.0);box(w,Vector3(-20,-.5,15),deg_to_rad(30.0))
	await physics_frame;await physics_frame
	var space:=w.get_world_3d().direct_space_state
	var contact=CONTACT.new();contact.configure(RID())
	var max_error:float=0.0;var count:int=0
	for i in range(meshes.size()):
		var tx:Transform3D=transforms[i]
		for x in [-.19,0.0,.19]:
			for z in [-.19,0.0,.19]:
				var pos:Vector3=tx*Vector3(x,0,z);var expected:float=top_at(meshes[i],tx,Vector2(pos.x,pos.z))
				if not is_finite(expected):continue
				var ray:=PhysicsRayQueryParameters3D.create(Vector3(pos.x,expected+1,pos.z),Vector3(pos.x,expected-1,pos.z),1)
				var hit:=space.intersect_ray(ray)
				assert(not hit.is_empty() and hit.collider==bodies[i])
				max_error=maxf(max_error,absf(hit.position.y-expected));count+=1
	assert(count==162 and max_error<.001)
	for z in [0.0,15.0]:
		var p:=Vector3(-20,0,z);var hit:Dictionary=contact.sample(space,p,0.0);assert(not hit.is_empty())
		var y:float=hit.position.y
		for gap in [-.20,.20]:
			var pt:=Vector3(p.x,y+gap,p.z);var lift:float=contact.correction(space,PackedVector3Array([pt]),y)
			assert(absf(lift+gap-CONTACT.CLEARANCE)<.001)
		var n:Vector3=contact.support_normal(space,Vector3(p.x,y,p.z),Vector3.FORWARD,hit.normal)
		assert(n.dot(hit.normal)>.999)
	# A discontinuity cannot tilt the actor onto a nearly vertical wall.
	box(w,Vector3(-20,.32,0),0.0)
	await physics_frame;await physics_frame
	var miss:=contact.sample(space,Vector3(-60,0,-60),0.0);assert(miss.is_empty())
	# Sweep the actual player-size capsule into each large rock variant on a flat floor.
	var floor_body:=StaticBody3D.new();var floor_col:=CollisionShape3D.new();var floor_shape:=BoxShape3D.new()
	floor_shape.size=Vector3(110,1,12);floor_col.shape=floor_shape;floor_body.add_child(floor_col);w.add_child(floor_body);floor_body.position=Vector3(45,-.5,60)
	for i in range(6):
		var mesh:Mesh=ROCK.make(i);var tx:=Transform3D(Basis(Vector3.UP,.4*i).scaled(Vector3.ONE*3.0),Vector3(i*18,1.1,60))
		ROCK.add_instance(w,ROCK.collision_for(mesh),tx)
	var actor:=CharacterBody3D.new();actor.collision_layer=2;actor.collision_mask=1
	var col:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.36;capsule.height=.72;col.shape=capsule;col.position.y=.36;actor.add_child(col);w.add_child(actor)
	var motor=MOTOR.new();motor.configure(actor)
	var side_count:int=0
	for i in range(6):
		actor.position=Vector3(i*18-5,.10,60);actor.velocity=Vector3.ZERO;motor.reset()
		for frame in range(25):
			await physics_frame;motor.step(actor,Vector3.ZERO,false,1.0/60.0)
		var rock_hit:bool=false
		for frame in range(110):
			await physics_frame;motor.step(actor,Vector3(5,0,0),false,1.0/60.0)
			for j in range(actor.get_slide_collision_count()):
				var hit_body=actor.get_slide_collision(j).get_collider()
				if hit_body is StaticBody3D and hit_body.get_meta("surface_kind","")=="rock":rock_hit=true
		print("SIDE ",i," rock_hit ",rock_hit," pos ",actor.position);assert(rock_hit and actor.position.x<i*18-.45,"Capsule crossed rock variant "+str(i))
		side_count+=1
	assert(side_count==6)
	print("ROCK_SIDE_PASS variants=",side_count)
	print("CONTACT_GEOMETRY_PASS rays=",count," max_error_m=",max_error," signed_correction ramp_normal no_hit")
	w.queue_free();await process_frame;quit()
