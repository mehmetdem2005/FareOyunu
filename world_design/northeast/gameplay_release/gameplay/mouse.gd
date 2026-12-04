extends CharacterBody3D
const POSE=preload("res://gameplay/slope_pose.gd")
const CONTROL=preload("res://gameplay/control_policy.gd")
const MOTOR=preload("res://gameplay/mouse_physics.gd")
const CONTACT=preload("res://gameplay/surface_contact.gd")
const GAIT=preload("res://gameplay/gait_clock.gd")
var gait=GAIT.new()
var gait_event_count:int=0
var gait_audio_count:int=0
var gait_last_pos:=Vector3.ZERO
var gait_pos_valid:bool=false
var gait_last_audio_tick:int=-1
var contact=CONTACT.new()
var motor=MOTOR.new()
@export_range(1.0,100.0,.1) var gravity_strength:float=18.0
@export_range(.1,2.0,.01) var jump_height:float=.45
@export_range(.005,.1,.001) var mouse_mass_kg:float=.035
var heading:=Vector3.FORWARD
var pose_up:=Vector3.UP
var follow_basis:=Basis.IDENTITY
var camera_ready:=false
var manual_orbit:bool=false
var idle_time:float=0.0
var visual_lift:float=0.0
var arm_fraction:float=1.0
var paw_indices:Array[int]=[]
var contact_gap:float=0.0
var jump_was_down:=false
@export_range(0.0,1.0) var camera_body_influence:float=.55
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
var surface_onsets:Dictionary={}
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
@export var move_speed:float=2.0
@export var run_speed:float=3.2
@export var walk_cycle_hz:float=3.5
@export var run_cycle_hz:float=5.0
var diag_requested_speed:float=0.0
var diag_cycle_hz:float=0.0
var diag_motion_ticks:int=0
var diag_motor_us:int=0
var diag_pose_us:int=0
var diag_camera_us:int=0
var diag_motion_peak_us:int=0
var diag_sprinting:bool=false
@export_range(0.9,3.0,0.05) var camera_distance:float=1.35
@export_range(0.35,1.2,0.05) var camera_height:float=.53
var camera_probe:=SphereShape3D.new()
var camera_query:=PhysicsShapeQueryParameters3D.new()
# Enabled only by the current immutable-world scene. For moving support bodies,
# terrain edits or network geometry changes invalidate or disable this contract.
var static_contact_cache_enabled:bool=false
var geometry_gate:RefCounted
var support_cache_valid:bool=false
var support_origin:=Vector3.ZERO
var support_heading:=Vector3.ZERO
var support_floor:=Vector3.ZERO
var support_value:=Vector3.UP
var pose_cache_valid:bool=false
var pose_origin:=Vector3.ZERO
var pose_basis:=Basis.IDENTITY
var pose_phase:float=0.0
var pose_lift:float=0.0
var camera_cache_valid:bool=false
var camera_aim:=Vector3.ZERO
var camera_goal:=Vector3.ZERO
var camera_safe:float=1.0
var camera_cast_count:int=0
var contact_cache_hits:int=0
var camera_cache_hits:int=0
const CACHE_REFRESH_TICKS:int=30
func invalidate_contact_cache():
	support_cache_valid=false;pose_cache_valid=false;camera_cache_valid=false
	contact.end_scope()
var animation:AnimationPlayer
var rig:Skeleton3D
func _ready():
	camera_probe.radius=.16
	camera_query.shape=camera_probe;camera_query.collision_mask=1;camera_query.exclude=[get_rid()]
	motor.configure(self)
	motor.gravity=gravity_strength;motor.jump_height=jump_height;motor.mass_kg=mouse_mass_kg
	collision_layer=2;collision_mask=1
	var col=CollisionShape3D.new();var cap=CapsuleShape3D.new();cap.radius=.36;cap.height=.72;col.shape=cap;col.position.y=.36;add_child(col)
	contact.configure(get_rid())
	# Explicit experiment switch: preserve existing game behavior by default.
	contact.exact_reuse_enabled=FileAccess.file_exists("user://fare_p5_exact_reuse_on")
	model=Node3D.new();add_child(model)
	var doc=GLTFDocument.new();var state=GLTFState.new()
	if doc.append_from_file("res://gameplay/assets/mouse_r39_corrected.glb",state)!=OK:
		push_error("Original mouse GLB could not load");return
	var imported=doc.generate_scene(state);model.add_child(imported);imported.rotation.y=PI
	for node in imported.find_children("*","MeshInstance3D",true,false):
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in range(node.mesh.get_surface_count()):
			var m=node.mesh.surface_get_material(i)
			if m is StandardMaterial3D:m.metallic=0.0
	for node in imported.find_children("*","Skeleton3D",true,false):rig=node;break
	for node in imported.find_children("*","AnimationPlayer",true,false):
		if node.has_animation("MouseRig"):
			animation=node;node.get_animation("MouseRig").loop_mode=Animation.LOOP_LINEAR;break
	if rig:
		for name in ["toes.L","toes.R","front_toes.L","front_toes.R"]:
			var idx:int=rig.find_bone(name)
			if idx>=0:paw_indices.append(idx)
	if animation:
		preload("res://gameplay/gait_retarget.gd").apply(animation.get_animation("MouseRig"))
		animation.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		animation.play("MouseRig");animation.seek(0.0,true);animation.pause()
	print("MOUSE_MODEL original R39 bones=",rig.get_bone_count() if rig else 0," animation=",animation!=null," paws=",paw_indices.size())
	audio_step=AudioStreamPlayer.new();audio_step.max_polyphony=4;audio_step.bus=&"Foley";add_child(audio_step)
	audio_bite=AudioStreamPlayer.new();audio_bite.stream=AudioStreamWAV.load_from_file("res://gameplay/audio/recorded/bite.wav");audio_bite.volume_db=-5;audio_bite.bus=&"Foley";add_child(audio_bite)
	var catalog:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/audio/recorded_manifest.json"))
	var levels:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/audio/recorded_levels.json"))
	var onsets:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://gameplay/audio/gait_audio_onsets.json"))
	for surface in catalog.steps:
		var bank:Array[AudioStream]=[]
		var gains:Array[float]=[]
		var offsets:Array[float]=[]
		for filename in catalog.steps[surface]:
			var stream=AudioStreamWAV.load_from_file("res://gameplay/audio/recorded/"+filename)
			if stream:
				bank.append(stream);gains.append(float(levels.get(filename,{}).get("walk_gain_db",-7.0)));offsets.append(float(onsets.get(filename,0.0)))
		surface_audio[surface]=bank;surface_gain[surface]=gains;surface_onsets[surface]=offsets
	print("RECORDED_STEP_BANKS ",surface_audio.keys())
func make_part(parent:Node3D,p:Vector3,sz:Vector3,mat:Material)->MeshInstance3D:
	var m=MeshInstance3D.new();var ball=SphereMesh.new();ball.radial_segments=12;ball.rings=6;ball.radius=.5;ball.height=1;m.mesh=ball;m.scale=sz;m.material_override=mat;m.position=p;m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;parent.add_child(m);return m
func _physics_process(dt):
	if not is_instance_valid(touch) or not is_instance_valid(cam):return
	if touch.has_method("consume_input_timing"):touch.consume_input_timing()
	var v:Vector2=touch.stick
	v+=Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	v=CONTROL.analog(v.limit_length())
	var mag:float=v.length()
	if not camera_ready:
		yaw=atan2(-heading.x,-heading.z)
		arm_fraction=1.0
	var ld:Vector2=touch.look_delta
	touch.look_delta=Vector2.ZERO
	if touch.recenter:
		manual_orbit=false;idle_time=1.0;touch.recenter=false
	if ld.length_squared()>0.0:
		var angles:Vector2=CONTROL.orbit(Vector2(yaw,pitch),ld,minf(touch.size.x,touch.size.y))
		yaw=angles.x;pitch=angles.y;manual_orbit=true
	# Never auto-rotate the movement reference while the stick is held.
	if mag>0.0 or touch.look_id!=-1:
		idle_time=0.0
	else:
		idle_time+=dt
		if not manual_orbit and idle_time>.35:
			yaw=CONTROL.follow_yaw(yaw,heading,6.0,dt)
	var dir:Vector3=CONTROL.direction(v,yaw)
	var run:bool=touch.sprint or Input.is_physical_key_pressed(KEY_SHIFT)
	var speed:float=run_speed if run else move_speed
	var target:=dir*speed
	diag_requested_speed=target.length()
	diag_sprinting=run
	var tick_started:=Time.get_ticks_usec()
	var key_jump:=Input.is_physical_key_pressed(KEY_SPACE)
	var jump_request:bool=touch.jump or (key_jump and not jump_was_down)
	jump_was_down=key_jump;touch.jump=false
	motor.gravity=gravity_strength;motor.jump_height=jump_height;motor.mass_kg=mouse_mass_kg
	var previous_position:Vector3=global_position
	var was_grounded:bool=is_on_floor()
	motor.step(self,target,jump_request,dt)
	var motor_finished:=Time.get_ticks_usec()
	diag_motor_us+=motor_finished-tick_started
	if global_position.y< -6:
		invalidate_contact_cache()
		global_position=spawn;velocity=Vector3.ZERO;camera_ready=false;last_cam=Vector3.ZERO;visual_lift=0.0;motor.reset();step_position_valid=false;gait.reset();previous_position=global_position
	if mag>0.0:heading=POSE.horizontal(dir)
	var stable:bool=static_contact_cache_enabled and geometry_gate!=null and geometry_gate.allows_reuse() and mag==0.0 and not jump_request and was_grounded and is_on_floor() and previous_position==global_position
	# Periodic refresh is bounded; all movement and world changes bypass the cache.
	if not stable or Engine.get_physics_frames()%CACHE_REFRESH_TICKS==0:invalidate_contact_cache()
	if geometry_gate!=null and geometry_gate.allows_reuse():
		contact.begin_scope(get_world_3d().direct_space_state)
	else:
		contact.end_scope()
	var n:Vector3=get_floor_normal() if is_on_floor() else pose_up.slerp(Vector3.UP,minf(dt*2,1.0))
	if is_on_floor():
		if stable and support_cache_valid and support_origin==global_position and support_heading==heading and support_floor==n:
			n=support_value;contact_cache_hits+=1
		else:
			support_origin=global_position;support_heading=heading;support_floor=n
			n=contact.support_normal(get_world_3d().direct_space_state,global_position,heading,n)
			support_value=n;support_cache_valid=stable
		# Ground tilt tracks the actual local plane without delayed sinking. Yaw stays smooth.
		pose_up=n
	else:
		pose_up=pose_up.slerp(n,1.0-exp(-dt*16.0)).normalized()
	var smooth_heading:Vector3=-POSE.smooth_frame(model.basis,POSE.frame(heading,pose_up),18.0,dt).z
	model.basis=POSE.frame(smooth_heading,pose_up)
	# The phase clock follows measured physical displacement, never requested joystick speed.
	var distance:float=GAIT.surface_distance(global_position-previous_position,n) if was_grounded and is_on_floor() else 0.0
	if distance>1.0:distance=0.0
	var events:Array[int]=[]
	diag_cycle_hz=0.0
	if animation and is_on_floor() and distance>.00005 and mag>.0:
		# Visual stride is deliberately decoupled from the old short measured toe excursion.
		# Speed remains physical; limit cycle rate on steep terrain and low frame rates.
		var visual_stride:float=speed/maxf(run_cycle_hz if run else walk_cycle_hz,.1)
		var effective_stride:float=maxf(visual_stride,distance/maxf(dt*(run_cycle_hz if run else walk_cycle_hz),.00001))
		diag_cycle_hz=distance/effective_stride/maxf(dt,.00001)
		events=gait.advance_distance(distance,effective_stride)
		animation.seek(gait.phase*GAIT.CLIP_LENGTH,true)
		gait_event_count+=events.size()
	# At rest freeze the last phase: no snap back to an unrelated pose.
	attack_cooldown=maxf(0,attack_cooldown-dt);attack_left=maxf(0,attack_left-dt)
	if (touch.attack or Input.is_physical_key_pressed(KEY_F)) and attack_cooldown<=0:
		attack_cooldown=.48;attack_left=.18;audio_bite.play();bite()
	touch.attack=false
	var contact_paws:=PackedVector3Array()
	var lunge:Vector3=Vector3.ZERO # Attack does not translate the mesh through a solid obstacle.
	model.position=lunge
	if is_on_floor():
		var lift:float
		if stable and pose_cache_valid and pose_origin==global_position and pose_basis==model.basis and pose_phase==gait.phase:
			lift=pose_lift;contact_cache_hits+=1
		else:
			contact_paws=paw_points()
			var probes:=contact_paws.duplicate()
			probes.append_array(body_points())
			lift=contact.correction(get_world_3d().direct_space_state,probes,global_position.y)
			pose_origin=global_position;pose_basis=model.basis;pose_phase=gait.phase;pose_lift=lift;pose_cache_valid=stable
		# Both signs are permitted. Upward correction is immediate; downward is
		# bounded to one small step of lag, rather than leaving the mouse hovering.
		visual_lift=lift
	else:
		visual_lift=lerpf(visual_lift,0.0,1.0-exp(-dt*6.0))
	model.position=lunge+Vector3.UP*visual_lift
	if not events.is_empty():
		if contact_paws.size()==8:
			for i in range(8):contact_paws[i]+=global_basis.y*visual_lift
		else:contact_paws=paw_points()
		# Contacts are paired closely in R39; avoid stacking two sounds in one tick.
		for paw in events:
			if Engine.get_physics_frames()-gait_last_audio_tick>=3:play_footfall(paw,run,contact_paws)
	contact.end_scope()
	var pose_finished:=Time.get_ticks_usec()
	diag_pose_us+=pose_finished-motor_finished
	update_camera(dt,n,stable)
	var tick_finished:=Time.get_ticks_usec()
	diag_camera_us+=tick_finished-pose_finished
	diag_motion_ticks+=1
	diag_motion_peak_us=maxi(diag_motion_peak_us,tick_finished-tick_started)
func diagnostic_motion()->Dictionary:
	var actual:=get_real_velocity()
	var tick_count:=maxi(diag_motion_ticks,1)
	var report:Dictionary={"requested_mps":diag_requested_speed,"actual_horizontal_mps":Vector2(actual.x,actual.z).length(),"sprint":diag_sprinting,"grounded":is_on_floor(),"wall":is_on_wall(),"gait_phase":gait.phase,"gait_cycle_hz":diag_cycle_hz,"gait_events_total":gait_event_count,"footfall_audio_total":gait_audio_count,"distance_total_m":gait.traveled,"contact_queries_total":contact.query_count,"contact_cache_hits_total":contact_cache_hits,"camera_casts_total":camera_cast_count,"physics_ticks":diag_motion_ticks,"motor_mean_us":float(diag_motor_us)/tick_count,"pose_contact_audio_mean_us":float(diag_pose_us)/tick_count,"camera_mean_us":float(diag_camera_us)/tick_count,"movement_peak_us":diag_motion_peak_us,"contact_probe_detail":contact.diagnostics()}
	if is_instance_valid(touch) and touch.has_method("diagnostic_input"):report["input"]=touch.diagnostic_input()
	diag_motion_ticks=0;diag_motor_us=0;diag_pose_us=0;diag_camera_us=0;diag_motion_peak_us=0
	return report
func apply_external_impulse(impulse_ns:Vector3):
	motor.impulse(impulse_ns)
func paw_points()->PackedVector3Array:
	var points:=PackedVector3Array()
	if not rig or paw_indices.size()!=4:return points
	rig.force_update_all_bone_transforms()
	for i in range(paw_indices.size()):
		var bone:Transform3D=rig.global_transform*rig.get_bone_global_pose(paw_indices[i])
		var length:float=.065 if i<2 else .035
		for t in [0.0,length]:
			points.append(bone.origin+bone.basis.y*float(t)-model.basis.y*.009)
	return points
func body_points()->PackedVector3Array:
	# Lower envelope of the R39 torso, head and rump, not its whiskers or tail.
	var points:=PackedVector3Array()
	for local in [Vector3(0,.075,-.37),Vector3(-.12,.095,-.22),Vector3(.12,.095,-.22),Vector3(-.15,.075,.02),Vector3(.15,.075,.02),Vector3(0,.065,.19)]:
		points.append(model.global_transform*local)
	return points
func paw_correction()->float:
	var points:=paw_points();points.append_array(body_points())
	return contact.correction(get_world_3d().direct_space_state,points,global_position.y)
func measured_paw_gap()->float:
	return contact.minimum_gap(get_world_3d().direct_space_state,paw_points(),global_position.y)
func measured_body_gap()->float:
	return contact.minimum_gap(get_world_3d().direct_space_state,body_points(),global_position.y)
func surface_at(p:Vector3)->String:
	var hit:Dictionary=contact.sample(get_world_3d().direct_space_state,p,p.y,CONTACT.Kind.FOOTFALL)
	if not hit.is_empty() and hit.collider is StaticBody3D and hit.collider.get_meta("surface_kind","")=="rock":return "stone"
	var ids:Vector3=terrain.data.get_texture_id(p)
	var id:int=int(ids.y if ids.z>0.5 else ids.x) if not is_nan(ids.x) and not is_nan(ids.y) else 8
	return STEP_SURFACES[id] if id>=0 and id<STEP_SURFACES.size() else "dirt"
func play_footfall(paw:int,run:bool,points:PackedVector3Array=PackedVector3Array()):
	if not is_on_floor():return
	if points.is_empty():points=paw_points()
	if points.size()!=8:return
	var surface:String=surface_at(points[paw*2+1])
	var bank:Array=surface_audio.get(surface,[])
	if bank.is_empty():return
	var index:int=randi_range(0,bank.size()-1)
	if bank.size()>1 and index==previous_step.get(surface,-1):index=(index+1)%bank.size()
	previous_step[surface]=index;last_surface=surface
	audio_step.stream=bank[index];audio_step.pitch_scale=randf_range(1.12,1.24)
	audio_step.volume_db=float(surface_gain[surface][index])+(2.0 if run else -1.0)
	audio_step.play(float(surface_onsets[surface][index]));gait_audio_count+=1;gait_last_audio_tick=Engine.get_physics_frames()
func bite():
	var f:Vector3=-model.basis.z;f.y=0;f=f.normalized()
	for target in get_tree().get_nodes_in_group("bite_target"):
		if not is_instance_valid(target):continue
		var d:Vector3=target.global_position-global_position
		if d.length()<1.7 and f.dot(d.normalized())>.35:
			var ray=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*.26,target.global_position+Vector3.UP*.1,1,[get_rid()])
			if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():target.take_hit(25);hits+=1;break
func update_camera(dt:float,_n:Vector3,stable:bool=false):
	# Position follows the mouse; pitch and roll follow its body, but yaw is
	# an independent orbit. No camera->movement->body->camera feedback loop.
	var wanted_up:=Vector3.UP.slerp(model.basis.y,camera_body_influence).normalized()
	var up:Vector3=wanted_up if not camera_ready else follow_basis.y.slerp(wanted_up,1.0-exp(-dt*camera_follow_rate)).normalized()
	var horizontal_front:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
	follow_basis=POSE.frame(horizontal_front,up)
	camera_ready=true
	var front:Vector3=-follow_basis.z
	var aim:=global_position+model.position+model.basis.y*.34
	var offset:=follow_basis*Vector3(0,-sin(pitch)*camera_distance,cos(pitch)*camera_distance)
	var goal:=aim+offset+follow_basis.y*(camera_height-.34)
	var h:float=terrain.data.get_height(goal)
	if is_finite(h):goal.y=maxf(goal.y,h+.20)
	var safe:float=1.0
	if stable and camera_cache_valid and camera_aim==aim and camera_goal==goal:
		safe=camera_safe;camera_cache_hits+=1
	else:
		camera_query.transform=Transform3D(Basis.IDENTITY,aim);camera_query.motion=goal-aim
		var fractions:=get_world_3d().direct_space_state.cast_motion(camera_query);camera_cast_count+=1
		if fractions.size()>0 and fractions[0]<1.0:safe=maxf(fractions[0]-.025,0.0)
		camera_aim=aim;camera_goal=goal;camera_safe=safe;camera_cache_valid=stable
	# Retract immediately on obstruction; recover smoothly without blending
	# world positions across the animal when rotating around it.
	arm_fraction=minf(safe,lerpf(arm_fraction,safe,1.0-exp(-dt*10.0)))
	var proposed:=aim+(goal-aim)*arm_fraction
	var hc:float=terrain.data.get_height(proposed)
	if is_finite(hc) and proposed.y<hc+.16:proposed=aim
	last_cam=proposed
	cam.global_position=last_cam
	var look:=aim+front*.16-last_cam
	if look.length_squared()>.0001:cam.global_basis=Basis.looking_at(look.normalized(),follow_basis.y)
