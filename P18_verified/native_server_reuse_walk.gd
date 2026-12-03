extends "res://pbr_draw_reuse_walk.gd"
var valid_ground_position:=Vector3(INF,INF,INF)
var ground_reads:=0
var ground_reuses:=0

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	# Only this immutable fixture opts in. Terrain editing must disable this.
	terrain.set_meta("mobile_static_collision_cache",true)
	shader_guard["collision_cache_requested"]=true
	status.text="Tam PBR · native sunucu komutu optimizasyonu"

func _walk(delta: float) -> void:
	if native_active:
		return
	var look: Vector2=stick.look_delta
	stick.look_delta=Vector2.ZERO
	yaw-=look.x*.003
	pitch=clampf(pitch-look.y*.003,-1.35,1.35)
	var rotation:=Vector3(pitch,yaw,0.0)
	if camera.rotation!=rotation:
		camera.rotation=rotation
	var axis: Vector2=stick.axis
	if not ci:
		axis+=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	axis=axis.limit_length(1.0)
	var direction:=Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw)
	var old:=camera.position
	var target:=old+direction*6.0*minf(delta,.25)
	target.x=clampf(target.x,2.0,509.0)
	target.z=clampf(target.z,2.0,509.0)
	# No native height query or position write at an unchanged, valid point
	# in this read-only fixture. Any teleport or movement triggers a query.
	if target==old and old==valid_ground_position:
		ground_reuses+=1
		return
	ground_reads+=1
	var h: float=terrain.data.get_height(target)
	if not is_finite(h):
		valid_ground_position=Vector3(INF,INF,INF)
		ground_misses+=1
		return
	target.y=h+1.7
	if camera.position!=target:
		camera.position=target
	valid_ground_position=camera.position
	if running and measure_clock!=0:
		moved_m+=Vector2(target.x-old.x,target.z-old.z).length()

func start() -> void:
	ground_reads=0
	ground_reuses=0
	shader_guard["collision_cache_requested"]=true
	shader_guard["collision_cache_start"]=terrain.get_meta("mobile_collision_cache_stats",{}).duplicate(true)
	super.start()

func finish() -> void:
	if running:
		shader_guard["collision_cache_end"]=terrain.get_meta("mobile_collision_cache_stats",{}).duplicate(true)
		shader_guard["ground_queries"]=ground_reads
		shader_guard["ground_query_reuses"]=ground_reuses
	super.finish()

func _smoke() -> void:
	await _settle()
	# Cross a cell, then return. Confirm the native cache actually activates.
	_pose(280,55,PI)
	await _settle()
	_pose(288,55,PI)
	await _settle()
	_pose(280,55,PI)
	await _settle()
	var stats: Dictionary=terrain.get_meta("mobile_collision_cache_stats",{})
	if stats.is_empty() or int(stats.get("hits",0))<=0:
		push_error("STOCK_GRASS_FAIL native collision cache inactive "+str(stats))
		get_tree().quit(1)
		return
	if int(stats.get("position_reads_avoided",0))<=0 or int(stats.get("disable_writes_avoided",0))<=0:
		push_error("STOCK_GRASS_FAIL physics server mirror inactive "+str(stats))
		get_tree().quit(1)
		return
	print("STOCK_SERVER_REUSE_READY ",JSON.stringify(stats))
	print("STOCK_COLLISION_CACHE_READY ",JSON.stringify(stats))
	var native: Dictionary=terrain.get_meta("stock_native_stats",{})
	if int(native.get("prefix_queries",0))<=0 or int(native.get("snap_bounds_reuses",0))<=0:
		push_error("STOCK_GRASS_FAIL occupancy prefix inactive")
		get_tree().quit(1)
		return
	print("STOCK_OCCUPANCY_READY ",JSON.stringify(native))
	await super._smoke()
