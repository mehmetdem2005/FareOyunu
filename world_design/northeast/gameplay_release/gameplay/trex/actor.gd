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
const CAMERA_BOOM:=Vector3(4.6,0.0,10.5)
const CAMERA_AIM_HEIGHT:=4.5
const CAMERA_DEFAULT_PITCH:=-.07
var pitch:=CAMERA_DEFAULT_PITCH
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
var npc_rng:=RandomNumberGenerator.new()
var npc_slot:=0
const WALK_SPEED:=7.5
const RUN_SPEED:=19.0
const WALK_STEP_DB:=2.0
const RUN_STEP_DB:=3.0
var npc_speed:=15.0
var npc_stop:=28.0
var npc_angle:=0.0
var arrived:=false
var player_roar_lock:=0.0
var roar_delay:=0.0
var active_npc:=false
var visual:Node3D
var player_last_roar_us:int=-1000000
const IMPACT=preload("res://gameplay/trex/impact.gd")
var step_audio:AudioStreamPlayer3D
var step_cursor:=-1.0
var step_count:=0
var shake_energy:=0.0
var shake_phase:=0.0
func invalidate_contact_cache():pass
func _ready():
	collision_layer=0 if is_npc else 2
	collision_mask=0 if is_npc else 1
	floor_max_angle=deg_to_rad(43.0)
	floor_snap_length=.65
	var body:=CollisionShape3D.new()
	var cap:=CapsuleShape3D.new();cap.radius=1.8;cap.height=6.0
	body.shape=cap;body.position.y=3.0;add_child(body)
	if is_npc:body.disabled=true
	animation=ASSET.instantiate_visual(self)
	visual=get_node("TrexVisual")
	if is_npc:
		npc_rng.randomize();npc_speed=npc_rng.randf_range(13.0,18.0);npc_stop=npc_rng.randf_range(24.0,36.0)
		npc_angle=float(npc_slot)*TAU/5.0+npc_rng.randf_range(-.35,.35)
		decision_left=npc_rng.randf_range(.1,.9)
		add_to_group("trex_npcs")
	elif is_instance_valid(touch):touch.roar_pressed.connect(roar)
	audio=AudioStreamPlayer3D.new();audio.position=Vector3(0,6.5,-5.0);audio.unit_size=12;audio.max_distance=110;add_child(audio)
	for path:String in ["res://gameplay/trex/assets/roar.ogg","res://gameplay/trex/assets/roar.wav","res://gameplay/trex/assets/roar.mp3"]:
		if ResourceLoader.exists(path):
			audio.stream=load(path);break
	audio.volume_db=-2.0
	audio.max_polyphony=1
	step_audio=AudioStreamPlayer3D.new()
	step_audio.unit_size=23.0
	step_audio.max_distance=70.0
	step_audio.max_polyphony=2
	step_audio.volume_db=WALK_STEP_DB
	add_child(step_audio)
	var path:="res://gameplay/trex/assets/stomp.wav"
	if FileAccess.file_exists(path):
		step_audio.stream=AudioStreamWAV.load_from_file(path)
	else:
		step_audio.stream=IMPACT.fallback_stream()
	# Load the supplied mono audio directly, also before Godot import.
	var roar_path:="res://gameplay/trex/assets/roar.ogg"
	if FileAccess.file_exists(roar_path):audio.stream=AudioStreamOggVorbis.load_from_file(roar_path)
	play_motion("idle")
	if is_npc:
		animation.seek(npc_rng.randf_range(0.0,animation.current_animation_length),true)
		animation.pause();visual.hide()
func play_motion(key:String):
	if animation==null:return
	var clip:String=key
	var rate:=1.15 if key=="run" else 1.0
	if key=="walk" and not ASSET.clips.has("walk"):
		# Explicit temporary approximation; proper foot-contact walk needs source rig inspection.
		clip="run";rate=.65
	if current==key and animation.is_playing():return
	# Walk and run share one source clip: change playback rate without restarting phase.
	if (current=="walk" or current=="run") and (key=="walk" or key=="run") and not ASSET.clips.has("walk") and animation.is_playing():
		current=key
		animation.speed_scale=rate
		return
	current=key
	step_cursor=-1.0
	animation.speed_scale=rate
	animation.play(ASSET.clips[clip],.16,1.0)
func roar():
	if animation==null:return
	if is_npc:
		if cooldown>0.0 or roar_left>0.0:return
	else:
		var now:=Time.get_ticks_usec()
		if now-player_last_roar_us<280000:return
		player_last_roar_us=now
	var clip:Animation=animation.get_animation(ASSET.clips["roar"])
	roar_left=maxf(.2,clip.length);cooldown=roar_left+npc_rng.randf_range(2.5,7.0) if is_npc else 0.0;roar_count+=1
	if not is_npc:player_roar_lock=.45
	current="roar";step_cursor=-1.0;animation.speed_scale=1.0
	animation.stop();animation.play(ASSET.clips["roar"],0.0);animation.advance(0.0)
	if audio.stream!=null:audio.play()
func add_impact(strength:float):
	shake_energy=minf(1.0,shake_energy+strength)
func update_footfalls():
	if current!="walk" and current!="run":
		step_cursor=-1.0
		return
	if not animation.is_playing() or (not is_npc and not is_on_floor()) or Vector2(velocity.x,velocity.z).length()<.25:
		step_cursor=-1.0
		return
	var phase:=animation.current_animation_position
	if step_cursor<0.0:
		step_cursor=phase
		return
	var events:=IMPACT.crossed(step_cursor,phase,animation.current_animation_length)
	step_cursor=phase
	for side:int in events:
		step_count+=1
		var strength:=1.0 if current=="run" else .72
		# Side-specific ground-local emitter; clip contact time follows playback rate.
		step_audio.position=Vector3(1.1*float(side),.12,0.0)
		step_audio.pitch_scale=1.0+.025*float(side)
		step_audio.volume_db=RUN_STEP_DB if current=="run" else WALK_STEP_DB
		if is_npc:step_audio.volume_db-=5.0
		if not is_npc or (is_instance_valid(target) and global_position.distance_to(target.global_position)<70.0):
			step_audio.play()
		if is_npc and is_instance_valid(target):
			var dist:=global_position.distance_to(target.global_position)
			if dist<30.0:target.add_impact(strength*.65*pow(1.0-dist/30.0,2.0))
		elif not is_npc:
			add_impact(strength)
func npc_think():
	desired=Vector3.ZERO;wants_roar=false
	if not is_instance_valid(target):return
	var gap:=target.global_position-global_position;gap.y=0
	var distance:=gap.length()
	if distance>135.0:
		seen=false;arrived=false;roar_delay=0.0
		return
	if not seen and distance<115.0:
		var ray:=PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*5.0,target.global_position+Vector3.UP*5.0,1)
		seen=get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if not seen:return
	var goal:=target.global_position+Vector3(cos(npc_angle),0,sin(npc_angle))*npc_stop
	var delta:=goal-global_position;delta.y=0
	# Keep personal approach slot across repeated roars.
	if delta.length()<4.0 or (arrived and delta.length()<10.0):
		if not arrived:roar_delay=npc_rng.randf_range(.3,2.5)
		arrived=true;wants_roar=true
		return
	arrived=false;roar_delay=0.0
	var forward:=delta.normalized()
	for peer:Node in get_tree().get_nodes_in_group("trex_npcs"):
		if peer==self:continue
		var away:Vector3=global_position-peer.global_position;away.y=0
		var d:=away.length()
		if d>.01 and d<24.0:forward+=away.normalized()*(24.0-d)/24.0*2.0
	for offset:float in [0.0,.65,-.65]:
		var test:=forward.normalized().rotated(Vector3.UP,offset)
		var p:=global_position+test*4.0
		var h:float=terrain.data.get_height(p)
		if not is_finite(h) or absf(h-global_position.y)>2.0:continue
		desired=test;return
func npc_tick(dt:float):
	if not is_instance_valid(target):return
	var distance:=global_position.distance_to(target.global_position)
	# Sleep expensive skeleton/audio work beyond the encounter range; no distant physics body.
	var enabled:=distance<165.0
	if enabled!=active_npc:
		active_npc=enabled;visual.visible=enabled
		if not enabled:
			animation.pause();audio.stop();step_audio.stop();seen=false;arrived=false;wants_roar=false;desired=Vector3.ZERO;velocity=Vector3.ZERO;roar_left=0.0;cooldown=0.0;roar_delay=0.0
		else:
			current="";play_motion("idle");animation.seek(npc_rng.randf_range(0.0,animation.current_animation_length),true)
	if not active_npc:return
	cooldown=maxf(0,cooldown-dt);roar_left=maxf(0,roar_left-dt)
	decision_left-=dt
	if decision_left<=0:
		npc_think();decision_left=npc_rng.randf_range(.35,.65)
	if wants_roar:
		var face:=target.global_position-global_position;face.y=0
		if face.length_squared()>.001:rotation.y=lerp_angle(rotation.y,atan2(-face.x,-face.z),minf(1.0,dt*5.0))
		roar_delay-=dt
		if roar_delay<=0.0 and cooldown<=0.0 and roar_left<=0.0:roar()
	var v:=desired*npc_speed if roar_left<=0.0 and not wants_roar else Vector3.ZERO
	velocity=velocity.move_toward(v,dt*24.0)
	var next:=global_position+Vector3(velocity.x,0,velocity.z)*dt
	if velocity.length_squared()>.04:
		var h:float=terrain.data.get_height(next)
		if is_finite(h) and absf(h-global_position.y)<1.0:
			next.y=h+.06
			global_position=next
			rotation.y=lerp_angle(rotation.y,atan2(-velocity.x,-velocity.z),minf(1.0,dt*5.0))
		else:
			velocity=Vector3.ZERO;desired=Vector3.ZERO
	if roar_left<=0.0:play_motion("run" if velocity.length_squared()>.25 else "idle")
	update_footfalls()
func _physics_process(dt:float):
	if is_npc:
		npc_tick(dt);return
	var begin:=Time.get_ticks_usec()
	cooldown=maxf(0,cooldown-dt);roar_left=maxf(0,roar_left-dt)
	var direction:=Vector3.ZERO
	var sprint:=false
	if not is_instance_valid(touch):return
	touch.consume_input_timing()
	var look:Vector2=touch.look_delta;touch.look_delta=Vector2.ZERO
	yaw-=look.x*.003;pitch=clampf(pitch-look.y*.003,-1.0,.65)
	if touch.recenter:
		yaw=rotation.y;pitch=CAMERA_DEFAULT_PITCH;touch.recenter=false
	var axis:Vector2=(touch.stick+Input.get_vector("ui_left","ui_right","ui_up","ui_down")).limit_length()
	direction=Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw)
	sprint=touch.sprint
	if touch.attack:touch.attack=false;roar()
	if touch.jump:touch.jump=false;direction=Vector3.ZERO;touch.stick=Vector2.ZERO
	player_roar_lock=maxf(0.0,player_roar_lock-dt)
	if player_roar_lock>0.0:direction=Vector3.ZERO
	elif roar_left>0.0 and direction.length_squared()>.01:roar_left=0.0
	requested_speed=direction.length()*(RUN_SPEED if sprint else WALK_SPEED)
	if direction.length_squared()>.0001:
		rotation.y=lerp_angle(rotation.y,atan2(-direction.x,-direction.z),minf(1,dt*6))
	var goal:=direction*(RUN_SPEED if sprint else WALK_SPEED)
	velocity.x=move_toward(velocity.x,goal.x,dt*36);velocity.z=move_toward(velocity.z,goal.z,dt*36)
	if player_roar_lock>0.0:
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
		play_motion("idle" if speed<.2 else ("run" if sprint and speed>9.0 else "walk"))
	update_footfalls()
	if not is_npc and is_instance_valid(cam):
		shake_energy=maxf(0.0,shake_energy-dt*4.5)
		shake_phase+=dt*TAU*8.0
		cam.v_offset=sin(shake_phase)*.13*shake_energy
		cam.h_offset=cos(shake_phase*.8)*.035*shake_energy
		var aim:=global_position+Vector3.UP*CAMERA_AIM_HEIGHT
		var offset:=CAMERA_BOOM.rotated(Vector3.RIGHT,pitch).rotated(Vector3.UP,yaw)
		var desired_camera:=aim+offset
		var ray:=PhysicsRayQueryParameters3D.create(aim,desired_camera,1,[get_rid()])
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():desired_camera=hit.position+hit.normal*.45
		cam.global_position=cam.global_position.lerp(desired_camera,minf(1,dt*8))
		cam.look_at(aim)
	var elapsed:=Time.get_ticks_usec()-begin
	ticks+=1;wall_us+=elapsed;peak_us=maxi(peak_us,elapsed)
func diagnostic_motion()->Dictionary:
	var report:Dictionary={"species":"trex","requested_mps":requested_speed,"distance_m":distance_m,"roars":roar_count,"footfall_events":step_count,"camera_shake_energy":shake_energy,"animation":current,"walk_is_approximation":not ASSET.clips.has("walk"),"physics_ticks":ticks,"tick_mean_us":float(wall_us)/maxi(ticks,1),"tick_max_us":peak_us}
	if is_instance_valid(touch):report["input"]=touch.diagnostic_input()
	ticks=0;wall_us=0;peak_us=0
	return report
