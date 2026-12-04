extends Control
signal roar_pressed
signal pbr_changed(enabled:bool)
signal occlusion_changed(enabled:bool)
var occlusion_enabled:bool=false
var pbr_enabled:bool=false
var move_id:int=-1
var look_id:int=-1
var start:=Vector2.ZERO
var stick:=Vector2.ZERO
var look_delta:=Vector2.ZERO
var last_look:=Vector2.ZERO
var attack:bool=false
var sprint:bool=false
var jump:bool=false
var recenter:bool=false
var diag_first_us:int=0
var diag_last_us:int=0
var diag_events:int=0
var diag_consumed:int=0
var diag_latency_sum:int=0
var diag_latency_max:int=0
var diag_last_latency:int=0
func mark_input():
	var now:=Time.get_ticks_usec()
	if diag_first_us==0:diag_first_us=now
	diag_last_us=now;diag_events+=1
func consume_input_timing():
	if diag_first_us==0:return
	var delay:=Time.get_ticks_usec()-diag_first_us
	diag_last_latency=Time.get_ticks_usec()-diag_last_us
	diag_latency_sum+=delay;diag_latency_max=maxi(diag_latency_max,delay);diag_consumed+=1
	diag_first_us=0;diag_last_us=0
func diagnostic_input()->Dictionary:
	var r:Dictionary={"events":diag_events,"consumed_batches":diag_consumed,"oldest_event_to_physics_mean_us":float(diag_latency_sum)/maxi(diag_consumed,1),"oldest_event_to_physics_max_us":diag_latency_max,"latest_event_to_physics_us":diag_last_latency,"touch_to_photon_us":null,"note":"Godot callback to physics consumption only; hardware touch and display latency unavailable"}
	diag_events=0;diag_consumed=0;diag_latency_sum=0;diag_latency_max=0
	return r
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(reset_controls)
func radius()->float:
	return maxf(minf(size.x,size.y)*.15,1.0)
func button_center(id:int)->Vector2:
	match id:
		0:return Vector2(size.x*.91,size.y*.82)
		1:return Vector2(size.x*.76,size.y*.90)
		2:return Vector2(size.x*.12,size.y*.13)
		3:return Vector2(size.x*.89,size.y*.13)
		4:return Vector2(size.x*.52,size.y*.13)
		_:return Vector2(size.x*.70,size.y*.13)
func reset_controls():
	move_id=-1;look_id=-1;stick=Vector2.ZERO;look_delta=Vector2.ZERO
	attack=false;jump=false;sprint=false;recenter=false
	queue_redraw()
func _notification(what:int):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT or what==NOTIFICATION_APPLICATION_PAUSED:
		reset_controls()
func _input(e):
	if e is InputEventScreenTouch:
		mark_input()
		var p:Vector2=e.position
		if e.pressed and not e.canceled:
			if e.index==move_id or e.index==look_id:return
			var hit:int=-1
			for i in range(6):
				if p.distance_to(button_center(i))<=radius()*.50:hit=i;break
			match hit:
				0:roar_pressed.emit()
				1:jump=true
				2:sprint=not sprint
				3:recenter=true
				4:toggle_pbr()
				5:toggle_occlusion()
				_:
					if p.x<size.x*.48 and p.y>size.y*.30 and move_id==-1:
						move_id=e.index;start=p;stick=Vector2.ZERO
					elif p.x>=size.x*.50 and look_id==-1:
						look_id=e.index;last_look=p
		else:
			if e.index==move_id:move_id=-1;stick=Vector2.ZERO
			if e.index==look_id:look_id=-1
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index==move_id:
			mark_input()
			stick=((e.position-start)/radius()).limit_length()
			queue_redraw()
		elif e.index==look_id:
			mark_input()
			look_delta+=e.position-last_look
			last_look=e.position
	elif e is InputEventMouseMotion and move_id==-1 and look_id==-1 and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		look_delta+=e.relative
func toggle_pbr():
	pbr_enabled=not pbr_enabled
	pbr_changed.emit(pbr_enabled)
	queue_redraw()
func toggle_occlusion():
	occlusion_enabled=not occlusion_enabled
	occlusion_changed.emit(occlusion_enabled)
	queue_redraw()
func _draw():
	var r:float=radius()
	var c:Vector2=start if move_id!=-1 else Vector2(size.x*.16,size.y*.76)
	draw_circle(c,r,Color(0,0,0,.24));draw_arc(c,r,0,TAU,48,Color(1,1,1,.4),2)
	draw_circle(c+stick*r,r*.37,Color(1,1,1,.42))
	var f=ThemeDB.fallback_font
	var names=["KUKRE","DUR","KOS: ACIK" if sprint else "KOS","KAMERA","PBR ACIK" if pbr_enabled else "PBR KAPALI","OCC ACIK" if occlusion_enabled else "OCC KAPALI"]
	for i in range(6):
		var p:Vector2=button_center(i)
		draw_circle(p,r*.50,Color(0,0,0,.35));draw_string(f,p+Vector2(-r*.36,5),names[i],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)
