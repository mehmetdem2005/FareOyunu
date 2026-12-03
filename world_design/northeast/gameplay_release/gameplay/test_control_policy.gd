extends SceneTree
const C=preload("res://gameplay/control_policy.gd")
const T=preload("res://gameplay/touch.gd")
func _initialize():call_deferred("run")
func touch(ui:Control,id:int,pos:Vector2,down:bool,cancel:bool=false):
	var e:=InputEventScreenTouch.new();e.index=id;e.position=pos;e.pressed=down;e.canceled=cancel;ui._input(e)
func drag(ui:Control,id:int,pos:Vector2):
	var e:=InputEventScreenDrag.new();e.index=id;e.position=pos;ui._input(e)
func run():
	assert(C.analog(Vector2(.1,0))==Vector2.ZERO)
	assert(is_equal_approx(C.analog(Vector2(.56,0)).length(),.5))
	for yaw in [-PI,-1.5,0.0,1.5,PI]:
		var forward:=C.direction(Vector2(0,-1),yaw)
		var right:=C.direction(Vector2(1,0),yaw)
		assert(absf(forward.dot(right))<.00001 and absf(forward.length()-1)<.00001)
	assert(C.orbit(Vector2.ZERO,Vector2(100,50),500).is_equal_approx(C.orbit(Vector2.ZERO,Vector2(200,100),1000)))
	assert(is_equal_approx(C.orbit(Vector2.ZERO,Vector2(0,900),500).y,C.MIN_PITCH))
	assert(is_equal_approx(C.orbit(Vector2.ZERO,Vector2(0,-900),500).y,C.MAX_PITCH))
	assert(C.signed_contact(1.0,1.1)<0 and C.signed_contact(1.0,.9)>0)
	var ui:Control=T.new();root.add_child(ui);ui.size=Vector2(1000,600)
	await process_frame
	ui.size=Vector2(1000,600)
	var l:=Vector2(160,450);var r:=Vector2(700,250)
	touch(ui,1,l,true);touch(ui,2,r,true)
	drag(ui,1,l+Vector2(50,-60));var stick:Vector2=ui.stick
	drag(ui,2,r+Vector2(80,30))
	assert(ui.move_id==1 and ui.look_id==2 and ui.stick==stick and ui.look_delta==Vector2(80,30))
	drag(ui,1,Vector2(750,400));assert(ui.look_delta==Vector2(80,30))
	drag(ui,2,Vector2(300,250));assert(ui.move_id==1 and ui.look_id==2)
	touch(ui,3,Vector2(200,450),true);assert(ui.move_id==1 and ui.look_id==2)
	touch(ui,4,ui.button_center(0),true);assert(ui.attack and ui.look_id==2)
	touch(ui,1,l,false,true);assert(ui.stick==Vector2.ZERO and ui.look_id==2)
	touch(ui,2,r,false);assert(ui.look_id==-1)
	touch(ui,5,r,true);touch(ui,6,l,true);drag(ui,6,l+Vector2(0,-70));ui.reset_controls()
	assert(ui.move_id==-1 and ui.look_id==-1 and ui.stick==Vector2.ZERO and ui.look_delta==Vector2.ZERO and not ui.attack)
	ui.queue_free();await process_frame
	print("CONTROL_POLICY_PASS deadzone analog orthogonal normalized_swipe pitch_clamp multitouch ownership cross_boundary third_finger cancel reset signed_contact")
	quit()
