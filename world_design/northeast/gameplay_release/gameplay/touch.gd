extends Control
var move_id := -1
var look_id := -1
var start := Vector2.ZERO
var stick := Vector2.ZERO
var look_delta := Vector2.ZERO
var attack := false
var sprint := false
var jump := false
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
func _input(e):
	if e is InputEventScreenTouch:
		var p:Vector2=e.position
		if e.pressed:
			if p.x > size.x*.84 and p.y > size.y*.69:
				attack=true
			elif p.x > size.x*.70 and p.y > size.y*.82:
				jump=true
			elif p.x < size.x*.25 and p.y < size.y*.24:
				sprint=not sprint
			elif p.x < size.x*.48 and move_id==-1:
				move_id=e.index;start=p;stick=Vector2.ZERO
			elif look_id==-1:
				look_id=e.index
		else:
			if e.index==move_id:move_id=-1;stick=Vector2.ZERO
			if e.index==look_id:look_id=-1
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index==move_id:
			var r:float=minf(size.x,size.y)*.15
			stick=((e.position-start)/r).limit_length()
			queue_redraw()
		elif e.index==look_id:look_delta+=e.relative
	elif e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		look_delta+=e.relative
func _draw():
	var r:float=minf(size.x,size.y)*.15
	var c:Vector2=start if move_id!=-1 else Vector2(size.x*.16,size.y*.76)
	draw_circle(c,r,Color(0,0,0,.24));draw_arc(c,r,0,TAU,48,Color(1,1,1,.4),2)
	draw_circle(c+stick*r,r*.37,Color(1,1,1,.42))
	var f=ThemeDB.fallback_font
	for item in [[Vector2(size.x*.91,size.y*.82),"ISIR"],[Vector2(size.x*.76,size.y*.90),"ZIPLA"],[Vector2(size.x*.12,size.y*.13),"KOS" if not sprint else "KOS: ACIK"]]:
		draw_circle(item[0],r*.56,Color(0,0,0,.35));draw_string(f,item[0]+Vector2(-r*.36,5),item[1],HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)
