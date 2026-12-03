extends "res://slim_shader_walk.gd"

var rf_collision_enabled:=false
var rf_collision_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	rf_collision_enabled=static_verified.get("ok",false)
	terrain.set_meta("mobile_fast_rf_collision_verified",rf_collision_enabled)
	rf_collision_button=_button(render_button.get_parent(),"Hızlı fizik: açık" if rf_collision_enabled else "Hızlı fizik: kapalı",_toggle_rf_collision)
	rf_collision_button.disabled=not static_verified.get("ok",false)

func _toggle_rf_collision() -> void:
	if running or native_active or diagnostic.active or not static_verified.get("ok",false):
		return
	rf_collision_enabled=not rf_collision_enabled
	terrain.set_meta("mobile_fast_rf_collision_verified",rf_collision_enabled)
	rf_collision_button.text="Hızlı fizik: açık" if rf_collision_enabled else "Hızlı fizik: kapalı"
	status.text="Fizik örnekleme yolu değişti; aynı çarpışma geometrisi."

func start() -> void:
	shader_guard["fast_rf_collision_requested"]=rf_collision_enabled
	super.start()
	if running and is_instance_valid(rf_collision_button):
		rf_collision_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(rf_collision_button):
		rf_collision_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	if not rf_collision_enabled:
		push_error("STOCK_GRASS_FAIL RF collision guard")
		get_tree().quit(1)
		return
	terrain.set_meta("mobile_fast_rf_verify",true)
	# Fresh cache; include region interiors and seams. Verification uses
	# original samples on each fast-path miss, never in phone gameplay.
	terrain.collision_mode=0
	terrain.collision_mode=1
	for p in [Vector2(280,55),Vector2(288,55),Vector2(127.75,128),Vector2(132,132),Vector2(509,509),Vector2(280,55)]:
		_pose(p.x,p.y,PI)
		await _settle()
	var stats: Dictionary=terrain.get_meta("mobile_collision_cache_stats",{})
	print("STOCK_FAST_RF_COLLISION ",JSON.stringify(stats))
	if int(stats.get("fast_rf_shapes",0))<=0 or int(stats.get("reference_samples",0))<=0 or int(stats.get("reference_mismatches",-1))!=0:
		push_error("STOCK_GRASS_FAIL RF collision sample mismatch")
		get_tree().quit(1)
		return
	terrain.set_meta("mobile_fast_rf_verify",false)
	await super._smoke()
