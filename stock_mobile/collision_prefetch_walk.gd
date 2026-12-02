extends "res://fast_rf_collision_walk.gd"

var prefetch_enabled:=false
var prefetch_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	prefetch_button=_button(render_button.get_parent(),"Fizik ön hazırlık: kapalı",_toggle_prefetch)
	prefetch_button.disabled=not static_verified.get("ok",false)

func _toggle_prefetch() -> void:
	if running or native_active or diagnostic.active or not rf_collision_enabled:
		return
	prefetch_enabled=not prefetch_enabled
	terrain.set_meta("mobile_collision_prefetch",prefetch_enabled)
	prefetch_button.text="Fizik ön hazırlık: açık" if prefetch_enabled else "Fizik ön hazırlık: kapalı"

func _toggle_rf_collision() -> void:
	super._toggle_rf_collision()
	if not rf_collision_enabled:
		prefetch_enabled=false
		terrain.set_meta("mobile_collision_prefetch",false)
		prefetch_button.text="Fizik ön hazırlık: kapalı"
	prefetch_button.disabled=not rf_collision_enabled

func start() -> void:
	shader_guard["collision_prefetch_requested"]=prefetch_enabled
	super.start()
	if running and is_instance_valid(prefetch_button):
		prefetch_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(prefetch_button):
		prefetch_button.disabled=not rf_collision_enabled

func _smoke() -> void:
	# Functional check, not timing benchmark. Start cold, move one 4m
	# physics cell, let optional preparation run, move one more cell.
	terrain.set_meta("mobile_collision_prefetch",true)
	terrain.set_meta("mobile_fast_rf_verify",true)
	_pose(280,56,PI)
	terrain.collision_mode=0
	terrain.collision_mode=1
	await _settle()
	_pose(284,56,PI)
	await _settle()
	for i in range(16):
		await RenderingServer.frame_post_draw
	_pose(288,56,PI)
	await _settle()
	var stats: Dictionary=terrain.get_meta("mobile_collision_cache_stats",{}).duplicate(true)
	var rays:=0
	for p in [Vector2(288,56),Vector2(300,56),Vector2(296,60),Vector2(292,48)]:
		var h: float=terrain.data.get_height(Vector3(p.x,0,p.y))
		var query:=PhysicsRayQueryParameters3D.create(Vector3(p.x,h+10,p.y),Vector3(p.x,h-10,p.y))
		var hit:=get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() and absf(float(hit.position.y)-h)<0.05:
			rays+=1
	stats["rays_ok"]=rays
	print("STOCK_COLLISION_PREFETCH ",JSON.stringify(stats))
	if int(stats.get("prefetch_hits",0))<=0 or int(stats.get("reference_mismatches",-1))!=0 or rays!=4:
		push_error("STOCK_GRASS_FAIL collision prefetch validation")
		get_tree().quit(1)
		return
	terrain.set_meta("mobile_collision_prefetch",false)
	terrain.set_meta("mobile_fast_rf_verify",false)
	await super._smoke()
