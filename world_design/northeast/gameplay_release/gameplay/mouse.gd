extends CharacterBody3D
const POSE=preload("res://gameplay/slope_pose.gd")
var heading:=Vector3.FORWARD
var pose_up:=Vector3.UP
var follow_basis:=Basis.IDENTITY
var camera_ready:=false
var move_reference_yaw:=0.4
var moving_before:=false
var orbit_yaw:=0.0
var manual_hold:=0.0
var visual_lift:=0.025
var jump_was_down:=false
@export_range(0.0,1.0) var camera_body_influence:float=.80
@export var camera_follow_rate:float=9.0
var terrain:Terrain3D
var touch:Control
var cam:Camera3D
var model:Node3D
var yaw:float=0.4
var pitch:float=-0.16
var step_time:float=0.0
var attack_cooldown:float=0.0
var attack_left:float=0.0
var audio_step:AudioStreamPlayer
var audio_bite:AudioStreamPlayer
var surface_audio:Dictionary={}
var surface_gain:Dictionary={}
var previous_step:Dictionary={}
var distance_since_step:float=0.0
var last_step_position:Vector3=Vector3.ZERO
var step_position_valid:bool=false
var last_surface:String=""
const STEP_SURFACES=["grass","grass","gravel","gravel","stone","sand","stone","grass","dirt","dirt","dirt","dirt","gravel","gravel","grass","gravel","gravel","gravel","gravel","stone","stone","stone","gravel","stone","dirt","sand","stone","sand"]
var spawn:=Vector3(650,25,810)
var last_cam:=Vector3.ZERO
var health:int=100
var hits:int=0
var move_speed:float=5.0
var run_speed:float=10.0
@export_range(0.9,3.0,0.05) var camera_distance:float=1.35
@export_range(0.35,1.2,0.05) var camera_height:float=.53
var camera_probe:=SphereShape3D.new()
var animation:AnimationPlayer
var rig:Skeleton3D
func _ready():
	camera_probe.radius=.16
	floor_max_angle=deg_to_rad(55);floor_snap_length=.65;safe_margin=.015
	floor_constant_speed=true;floor_stop_on_slope=true;floor_block_on_wall=true
	collision_layer=2;collision_mask=1
	var col=CollisionShape3D.new();var cap=CapsuleShape3D.new();cap.radius=.22;cap.height=.58;col.shape=cap;col.position.y=.32;add_child(col)
	model=Node3D.new();add_child(model)
	var doc=GLTFDocument.new();var state=GLTFState.new()
	if doc.append_from_file("res://gameplay/assets/mouse_r39_corrected.glb",state)!=OK:
		push_error("Original mouse GLB could not load");return
	var imported=doc.generate_scene(state);model.add_child(imported);imported.rotation.y=PI
	for node in imported.find_children("*","MeshInstance3D",true,false):
		node.cast_shadow=0
		for i in range(node.mesh.get_surface_count()):
			var m=node.mesh.surface_get_material(i)
			if m is StandardMaterial3D:m.metallic=0.0
	for node in imported.find_children("*","Skeleton3D",true,false):rig=node;break
	for node in imported.find_children("*","AnimationPlayer",true,false):
		if node.has_animation("MouseRig"):
			animation=node;node.get_animation("MouseRig").loop_mode=Animation.LOOP_LINEAR;break
	print("MOUSE_MODEL original R39 bones=",rig.get_bone_count() if rig else 0," animation=",animation!=null)
	audio_step=AudioStreamPlayer.new();audio_step.max_polyphony=2;audio_step.bus=&"Foley";add_child(audio_step)
	audio_bite=AudioStreamPlayer.new();audio_bite.stream=AudioStreamWAV.load_from_file("res://gameplay/audio/recorded/bite.wav");audio_bite.volume_db=-5;audio_bite.bus=&"Foley";add_child(audio_bite)
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/audio/recorded_manifest.json"))
	var levels:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/audio/recorded_levels.json"))
	for surface in catalog.steps:
		var bank:Array[AudioStream]=[]
		var gains:Array[float]=[]
		for filename in catalog.steps[surface]:
			var stream=AudioStreamWAV.load_from_file("res://gameplay/audio/recorded/"+filename)
			if stream:
				bank.append(stream);gains.append(float(levels.get(filename,{}).get("walk_gain_db",-7.0)))
		surface_audio[surface]=bank;surface_gain[surface]=gains
	print("RECORDED_STEP_BANKS ",surface_audio.keys())
func make_part(parent:Node3D,p:Vector3,sz:Vector3,mat:Material)->MeshInstance3D:
	var m=MeshInstance3D.new();var ball=SphereMesh.new();ball.radial_segments=12;ball.rings=6;ball.radius=.5;ball.height=1;m.mesh=ball;m.scale=sz;m.material_override=mat;m.position=p;m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(m);return m
func _physics_process(dt):
	if not is_instance_valid(touch) or not is_instance_valid(cam):return
	var v:Vector2=touch.stick
	v+=Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	v=v.limit_length();var mag:float=v.length();if mag<.1:v=Vector2.ZERO;mag=0
	var ld:Vector2=touch.look_delta;touch.look_delta=Vector2.ZERO
	manual_hold=maxf(0.0,manual_hold-dt)
	if ld.length_squared()>0.0:
		orbit_yaw=wrapf(orbit_yaw-ld.x*.005,-PI,PI)
		pitch=clampf(pitch-ld.y*.004,-.85,.35)
		manual_hold=1.5
	# Fix movement reference for a held stick, avoiding a feedback loop with auto-follow.
	if mag>.1 and (not moving_before or ld.length_squared()>0.0):
		move_reference_yaw=yaw-ld.x*.005
	moving_before=mag>.1
	var dir:=Vector3(v.x,0,v.y).rotated(Vector3.UP,move_reference_yaw)
	var run:bool=touch.sprint or Input.is_physical_key_pressed(KEY_SHIFT)
	var speed:float=run_speed if run else move_speed
	var target:=dir*speed
	var a:float=1.0-exp(-dt*(19.0 if mag>0 else 26.0))
	velocity.x=lerpf(velocity.x,target.x,a);velocity.z=lerpf(velocity.z,target.z,a)
	var key_jump:=Input.is_physical_key_pressed(KEY_SPACE)
	if is_on_floor():
		velocity.y=-.9
		if touch.jump or (key_jump and not jump_was_down):velocity.y=4.0
	else:velocity.y-=18*dt
	jump_was_down=key_jump;touch.jump=false
	# CharacterBody stays gravity-aligned: floor_constant_speed + snap solve the slope.
	var q:Vector3=global_position+Vector3(velocity.x,0,velocity.z)*dt
	var ground:float=terrain.data.get_height(q)
	if not is_finite(ground) or ground<.35:velocity.x=0;velocity.z=0
	move_and_slide()
	if global_position.y< -6:
		global_position=spawn;velocity=Vector3.ZERO;camera_ready=false;last_cam=Vector3.ZERO
	if mag>.1:heading=POSE.horizontal(dir)
	var n:Vector3=get_floor_normal() if is_on_floor() else pose_up.slerp(Vector3.UP,minf(dt*2,1.0))
	pose_up=pose_up.slerp(n,1.0-exp(-dt*16.0)).normalized()
	model.basis=POSE.smooth_frame(model.basis,POSE.frame(heading,pose_up),18.0,dt)
	if mag>.1 and manual_hold<=0.0:orbit_yaw=lerp_angle(orbit_yaw,0.0,1.0-exp(-dt*4.0))
	if animation:
		if mag>.1 and is_on_floor():
			if not animation.is_playing():animation.play("MouseRig",.08)
			animation.speed_scale=(1.45 if run else .80)*clampf(mag,.25,1.0)
		elif animation.is_playing():animation.pause()
	update_footsteps(run,mag)
	attack_cooldown=maxf(0,attack_cooldown-dt);attack_left=maxf(0,attack_left-dt)
	if (touch.attack or Input.is_physical_key_pressed(KEY_F)) and attack_cooldown<=0:
		attack_cooldown=.48;attack_left=.18;audio_bite.play();bite()
	touch.attack=false
	var lunge:Vector3=-model.basis.z*sin(attack_left/.18*PI)*.13
	var lift:float=POSE.clearance(terrain.data,global_position+lunge,model.basis) if is_on_floor() else .025
	visual_lift=maxf(lift,lerpf(visual_lift,lift,1.0-exp(-dt*18.0)))
	model.position=lunge+Vector3.UP*visual_lift
	update_camera(dt,n)
func surface_at(p:Vector3)->String:
	var ids:Vector3=terrain.data.get_texture_id(p)
	var id:int=int(ids.y if ids.z>0.5 else ids.x) if not is_nan(ids.x) and not is_nan(ids.y) else 8
	return STEP_SURFACES[id] if id>=0 and id<STEP_SURFACES.size() else "dirt"
func update_footsteps(run:bool,mag:float):
	var p:=global_position
	var traveled:=Vector2(p.x-last_step_position.x,p.z-last_step_position.z).length() if step_position_valid else 0.0
	last_step_position=p;step_position_valid=true
	if not is_on_floor() or mag<=.1 or traveled>2.5:
		distance_since_step=0.0;return
	distance_since_step+=traveled
	var spacing:float=.88 if run else .64
	if distance_since_step<spacing:return
	distance_since_step=fmod(distance_since_step,spacing)
	var surface=surface_at(p)
	var bank:Array=surface_audio.get(surface,[])
	if bank.is_empty():return
	var index:int=randi_range(0,bank.size()-1)
	if bank.size()>1 and index==previous_step.get(surface,-1):index=(index+1)%bank.size()
	previous_step[surface]=index;last_surface=surface
	audio_step.stream=bank[index];audio_step.pitch_scale=randf_range(1.12,1.29);audio_step.volume_db=float(surface_gain[surface][index])+(3.0 if run else 0.0)+randf_range(-.7,.7);audio_step.play()
func bite():
	var f:Vector3=-model.basis.z;f.y=0;f=f.normalized()
	for target in get_tree().get_nodes_in_group("bite_target"):
		if not is_instance_valid(target):continue
		var d:Vector3=target.global_position-global_position
		if d.length()<1.7 and f.dot(d.normalized())>.35:
			var ray=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.26,target.global_position+Vector3.UP*.1,1,[get_rid()])
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():target.take_hit(25);hits+=1;break
func update_camera(dt:float,_n:Vector3):
	# The visual's heading AND pitch/roll determine the rig, not world-up look_at.
	var up:=Vector3.UP.slerp(model.basis.y,camera_body_influence).normalized()
	var f:=(-model.basis.z).rotated(up,orbit_yaw)
	var target_basis:=POSE.frame(f,up)
	if not camera_ready:
		follow_basis=target_basis;camera_ready=true
	else:follow_basis=POSE.smooth_frame(follow_basis,target_basis,camera_follow_rate,dt)
	var front:Vector3=-follow_basis.z
	var flat:=POSE.horizontal(front)
	yaw=atan2(-flat.x,-flat.z)
	var aim:=global_position+model.position+model.basis.y*.34
	var offset:=follow_basis*Vector3(0,-sin(pitch)*camera_distance,cos(pitch)*camera_distance)
	var goal:=aim+offset+follow_basis.y*(camera_height-.34)
	var proposed:=goal if last_cam==Vector3.ZERO else last_cam.lerp(goal,1.0-exp(-dt*14.0))
	var h:float=terrain.data.get_height(proposed)
	if is_finite(h):proposed.y=maxf(proposed.y,h+.26)
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=camera_probe;query.transform=Transform3D(Basis.IDENTITY,aim);query.motion=proposed-aim;query.collision_mask=1;query.exclude=[get_rid()]
	var fractions:=get_world_3d().direct_space_state.cast_motion(query)
	if fractions.size()>=1 and fractions[0]<1.0:proposed=aim+(proposed-aim)*maxf(fractions[0]-.025,0.0)
	# If the interpolated path is blocked, retract immediately; never push through a collider.
	var hc:float=terrain.data.get_height(proposed)
	if is_finite(hc) and proposed.y<hc+.16:proposed=aim
	last_cam=proposed
	cam.global_position=last_cam
	var look:=aim+front*.16-last_cam
	if look.length_squared()>.0001:cam.global_basis=Basis.looking_at(look.normalized(),follow_basis.y)
