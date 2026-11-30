extends Control
var finger: int=-1
var look_finger: int=-1
var axis:=Vector2.ZERO
var look_delta:=Vector2.ZERO
var center:=Vector2.ZERO
var radius:=74.0
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func _draw() -> void:
	var base:=Vector2(105,size.y-105)
	var at:=center if finger>=0 else base
	draw_circle(at,radius,Color(.05,.09,.12,.38))
	draw_arc(at,radius,0,TAU,48,Color(.8,.9,1,.65),2.0,true)
	draw_circle(at+axis*radius*.65,28,Color(.8,.9,1,.65))
	draw_string(ThemeDB.fallback_font,base+Vector2(-40,100),"Hareket",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
func consume(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x<size.x*.47 and event.position.y>size.y*.43 and finger<0:
				finger=event.index
				center=event.position
				axis=Vector2.ZERO
				queue_redraw()
				return true
			elif event.position.x>size.x*.48 and event.position.y>size.y*.23 and look_finger<0:
				look_finger=event.index
				return true
		elif event.index==finger:
			finger=-1
			axis=Vector2.ZERO
			queue_redraw()
			return true
		elif event.index==look_finger:
			look_finger=-1
			return true
	elif event is InputEventScreenDrag:
		if event.index==finger:
			axis=((event.position-center)/radius).limit_length(1.0)
			queue_redraw()
			return true
		elif event.index==look_finger:
			look_delta+=event.relative
			return true
	return false
func reset() -> void:
	finger=-1
	look_finger=-1
	axis=Vector2.ZERO
	look_delta=Vector2.ZERO
	queue_redraw()
