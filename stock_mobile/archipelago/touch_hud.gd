extends Control
## Viewport-relative HUD; no textures, no input interception.
var axis:=Vector2.ZERO
var held:=false
var anchor:=Vector2.ZERO
var radius:=64.0
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_layout)
	_layout()
func _layout() -> void:
	radius=clampf(minf(size.x,size.y)*.115,42.0,120.0)
	queue_redraw()
func home() -> Vector2:
	return Vector2(radius*1.65,size.y-radius*1.65)
func jump_center() -> Vector2:
	return Vector2(size.x-radius*1.32,size.y-radius*1.42)
func jump_hit(p: Vector2) -> bool:
	return p.distance_to(jump_center())<=radius*.72
func begin(p: Vector2) -> void:
	anchor=p
	held=true
	axis=Vector2.ZERO
	queue_redraw()
func update_axis(p: Vector2) -> Vector2:
	axis=(p-anchor).limit_length(radius)/radius
	if axis.length()<.08:
		axis=Vector2.ZERO
	queue_redraw()
	return axis
func reset() -> void:
	held=false
	axis=Vector2.ZERO
	queue_redraw()
func _draw() -> void:
	var c:=anchor if held else home()
	draw_circle(c,radius,Color(.04,.07,.08,.36))
	draw_arc(c,radius,0,TAU,64,Color(1,1,1,.55),2.0,true)
	draw_circle(c+axis*radius,radius*.37,Color(.85,.93,.96,.70))
	var j:=jump_center()
	draw_circle(j,radius*.60,Color(.04,.07,.08,.45))
	draw_arc(j,radius*.60,0,TAU,48,Color(1,1,1,.65),2.0,true)
	draw_polyline(PackedVector2Array([j+Vector2(-radius*.22,radius*.08),j+Vector2(0,-radius*.16),j+Vector2(radius*.22,radius*.08)]),Color.WHITE,3.0,true)
	draw_line(j+Vector2(0,-radius*.16),j+Vector2(0,radius*.26),Color.WHITE,3.0,true)
