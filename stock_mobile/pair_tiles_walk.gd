extends "res://matte_albedo_walk.gd"

var batch_enabled:=false
var batch_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	batch_button=_button(render_button.get_parent(),"Parça birleştirme: kapalı",_toggle_batch)
	batch_button.disabled=not static_verified.get("ok",false)

func _set_batch(enabled: bool) -> void:
	batch_enabled=enabled
	terrain.set_meta("mobile_pair_tiles",enabled)
	terrain.mesh_lods=5
	terrain.mesh_lods=4
	if is_instance_valid(batch_button):
		batch_button.text="Parça birleştirme: açık" if enabled else "Parça birleştirme: kapalı"

func _toggle_batch() -> void:
	if running or native_active or diagnostic.active or not static_verified.get("ok",false):
		return
	_set_batch(not batch_enabled)
	status.text="Aynı LOD'da komşu parçalar birleşik" if batch_enabled else "Orijinal ayrı parçalar"

func start() -> void:
	shader_guard["pair_tiles_requested"]=batch_enabled
	super.start()
	if running and is_instance_valid(batch_button):
		batch_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(batch_button):
		batch_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	albedo_only=false
	static_enabled=true
	_apply_material()
	# Include outer boundaries, region seams and sub-cell morph offsets.
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(3,3,PI),Vector3(509,509,0),Vector3(256.125,256.375,PI*.25)]
	for pose in poses:
		_pose(pose.x,pose.y,pose.z)
		_set_batch(false)
		await _settle()
		var original:=await _image()
		var old_stats: Dictionary=terrain.get_meta("stock_native_stats",{}).duplicate(true)
		var old_draws:=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var old_prims:=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_set_batch(true)
		await _settle()
		var candidate:=await _image()
		var diff:=_diff(original,candidate)
		var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
		diff["old_instances"]=old_stats.get("instances",0)
		diff["new_instances"]=stats.get("instances",0)
		diff["old_draws"]=old_draws
		diff["new_draws"]=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		diff["old_primitives"]=old_prims
		diff["new_primitives"]=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		diff["tile_groups_lod0"]=stats.get("tile_groups_lod0",0)
		diff["tile_groups_lodn"]=stats.get("tile_groups_lodn",0)
		print("STOCK_PAIR_VISUAL ",JSON.stringify(diff))
		if int(diff.get("max_delta",999))>1 or not stats.get("pair_tiles",false) or int(stats.get("instances",999))>=int(old_stats.get("instances",0)):
			push_error("STOCK_GRASS_FAIL pair tiles visual or count mismatch")
			get_tree().quit(1)
			return
	_set_batch(false)
	print("STOCK_PAIR_READY")
	panel.show()
	stick.show()
	await super._smoke()
