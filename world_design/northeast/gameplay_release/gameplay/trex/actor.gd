extends CharacterBody3D
const ASSET=preload("res://gameplay/trex/model.gd")
var terrain:Terrain3D
var touch:Control
var cam:Camera3D
var target:CharacterBody3D
var is_npc:=false
var spawn:=Vector3.ZERO
var health:=100
var hits:=0
var static_contact_cache_enabled:=false
var animation:AnimationPlayer
var audio:AudioStreamPlayer3D
var current:="idle"
var yaw:=0.0
var pitch:=-.25
var roar_left:=0.0
var cooldown:=0.0
var decision_left:=0.0
var desired:=Vector3.ZERO
var wants_roar:=false
var roar_count:=0
var requested_speed:=0.0
var distance_m:=0.0
var ticks:=0
var wall_us:=0
var peak_us:=0
var last_player_pos:=Vector3.ZERO
var seen:=false
func invalidate_contact_cache():pass
func _ready():
	collision_layer=4 if is_npc else 2
	collision_mask=1|2|4 if is_npc else 1|4
	floor_max_angle=deg_to_rad(43.0)
	floor_snap_length=.65
	var body:=CollisionShape3D.new()
	var cap:=CapsuleShape3D.new();cap.radius=1.2;cap.height=3.8
	body.shape=cap;body.position.y=1.9;add_child(body)
	animation=ASSET.instantiate_visual(self)
	audio=AudioStreamPlayer3D.new();audio.position=Vector3(0,3.8,-2.5);audio.unit_size=12;audio.max_distance=110;add_child(audio)
	for path:String in ["res://gameplay/trex/assets/roar.ogg","res://gameplay/trex/assets/roar.wav","res://gameplay/trex/assets/roar.mp3"]:
		if ResourceLoader.exists(path):
			audio.stream=load(path);break
	play_motion("idle")
func play_motion(key:String):
	if animation==null:return
	var clip:String=key
	var rate:=1.0
	if key=="walk" and not ASSET.clips.has("walk"):
		# Explicit temporary approximation; proper foot-contact walk needs source rig inspection.
		clip="run";rate=.52
	if current==key and animation.is_playing():return
	current=key
	animation.play(ASSET.clips[clip],.16,rate)
func roar():
	if cooldown>0.0 or roar_left>0.0:return
	var clip:Animation=animation.get_animation(ASSET.clips["roar"])
	roar_left=maxf(.2,clip.length);cooldown=roar_left+3.5;roar_count+=1
	play_motion("roar")
	if audio.stream!=null:audio.play()
func npc_think():
	desired=Vector3.ZERO;wants_roar=false
	if not is_instance_valid(target):return
	var gap:=target.global_position-global_position;gap.y=0
	var distance:=gap.length()
	if distance>95.0:
		seen=false;return
	if distance<75.0 and not seen:
		# Ray against terrain and static obstacles; no wall vision.
		var ray:=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*3.3,target.global_position+Vector3.UP*3.3,1,[get_rid()])
		seen=get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if not seen:return
	var forward:=gap.normalized()
	if distance<=9.0:
		wants_roar=true;return
	var direction:=forward
	# Local collision avoidance only, no global navigation mesh in the experiment.
	for offset:float in [0.0,.65,-.65,1.25,-1.25]:
		var test:=forward.rotated(Vector3.UP,offset)
		var p:=global_position+test*3.5
		var h:float=terrain.data.get_height(p)
		if not is_finite(h) or absf(h-global_position.y)>2.4:continue
		var ray:=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*1.6,p+Vector3.UP*1.6,1|4,[get_rid()])
		if get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			direction=test;desired=direction;return
func _physics_process(dt:float):
	var begin:=Time.get_ticks_usec()
	cooldown=maxf(0,cooldown-dt);roar_left=maxf(0,roar_left-dt)
	var direction:=Vector3.ZERO
	var sprint:=false
	if is_npc:
		decision_left-=dt
		if decision_left<=0:
			npc_think();decision_left=.15
		direction=desired
		sprint=true
		if wants_roar and is_instance_valid(target):
			var to:=target.global_position-global_position;to.y=0
			if to.length_squared()>.001:rotation.y=lerp_angle(rotation.y,atan2(-to.x,-to.z),minf(1,dt*5))
			roar()
	else:
		if not is_instance_valid(touch):return
		touch.consume_input_timing()
		var look:Vector2=touch.look_delta;touch.look_delta=Vector2.ZERO
		yaw-=look.x*.003;pitch=clampf(pitch-look.y*.003,-1.0,.65)
		if touch.recenter:
			yaw=rotation.y;pitch=-.25;touch.recenter=false
		var axis:Vector2=(touch.stick+Input.get_vector("ui_left","ui_right","ui_up","ui_down")).limit_length()
		direction=Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw)
		sprint=touch.sprint
		if touch.attack:touch.attack=false;roar()
		if touch.jump:touch.jump=false;direction=Vector3.ZERO;touch.stick=Vector2.ZERO
	if roar_left>0:direction=Vector3.ZERO
	requested_speed=direction.length()*(9.0 if sprint else 3.2)
	if direction.length_squared()>.0001:
		rotation.y=lerp_angle(rotation.y,atan2(-direction.x,-direction.z),minf(1,dt*6))
	var goal:=direction*(9.0 if sprint else 3.2)
	velocity.x=move_toward(velocity.x,goal.x,dt*16);velocity.z=move_toward(velocity.z,goal.z,dt*16)
	if roar_left>0 or (is_npc and wants_roar):
		velocity.x=0;velocity.z=0
	if not is_on_floor():velocity.y-=18.0*dt
	else:velocity.y=-.3
	var old:=global_position
	move_and_slide()
	distance_m+=Vector2(global_position.x-old.x,global_position.z-old.z).length()
	if global_position.y<-60:
		global_position=spawn;velocity=Vector3.ZERO
	if roar_left<=0:
		var speed:=Vector2(velocity.x,velocity.z).length()
		play_motion("idle" if speed<.2 else ("run" if speed>5.0 else "walk"))
	if not is_npc and is_instance_valid(cam):
		var aim:=global_position+Vector3.UP*3.4
		var offset:=Vector3(0,0,17).rotated(Vector3.RIGHT,pitch).rotated(Vector3.UP,yaw)
		var desired_camera:=aim+offset
		var ray:=PhysicsRayQueryParameters3D.create(aim,desired_camera,1,[get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():desired_camera=hit.position+hit.normal*.45
		cam.global_position=cam.global_position.lerp(desired_camera,minf(1,dt*8))
		cam.look_at(aim)
	var elapsed:=Time.get_ticks_usec()-begin
	ticks+=1;wall_us+=elapsed;peak_us=maxi(peak_us,elapsed)
func diagnostic_motion()->Dictionary:
	var report:Dictionary={"species":"trex","requested_mps":requested_speed,"distance_m":distance_m,"roars":roar_count,"animation":current,"walk_is_approximation":not ASSET.clips.has("walk"),"physics_ticks":ticks,"tick_mean_us":float(wall_us)/maxi(ticks,1),"tick_max_us":peak_us}
	if is_instance_valid(touch):report["input"]=touch.diagnostic_input()
	ticks=0;wall_us=0;peak_us=0
	return report
