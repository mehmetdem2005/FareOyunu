extends "res://pair_tiles_walk.gd"

const SLIM_VARIANTS={
	"res://static_rf_pbr.gdshader": preload("res://slim_static_rf_pbr.gdshader"),
	"res://dense_rf_pbr.gdshader": preload("res://slim_dense_rf_pbr.gdshader"),
	"res://raw_surface_static.gdshader": preload("res://slim_raw_surface_static.gdshader"),
	"res://raw_surface_atlas.gdshader": preload("res://slim_raw_surface_atlas.gdshader"),
	"res://static_rf_albedo.gdshader": preload("res://slim_static_rf_albedo.gdshader"),
	"res://dense_rf_albedo.gdshader": preload("res://slim_dense_rf_albedo.gdshader"),
}
var slim_enabled:=false
var slim_applied:=false
var slim_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	slim_button=_button(render_button.get_parent(),"GPU hafif shader: kapalı",_toggle_slim)
	slim_button.disabled=not static_verified.get("ok",false)

func _render_shader(shader: Shader, cache: bool=false) -> bool:
	slim_applied=false
	if slim_enabled and static_enabled and not cache and SLIM_VARIANTS.has(shader.resource_path):
		var selected: Shader=SLIM_VARIANTS[shader.resource_path]
		slim_applied=true
		return super._render_shader(selected,cache)
	return super._render_shader(shader,cache)

func _apply_material() -> void:
	super._apply_material()
	shader_guard["slim_shader"]=slim_applied
	if slim_applied and is_instance_valid(grass_shader):
		shader_guard["shader_sha256"]=grass_shader.code.sha256_text()
		status.text+=" · GPU hafif shader"

func _toggle_slim() -> void:
	if running or native_active or diagnostic.active or not static_verified.get("ok",false):
		return
	slim_enabled=not slim_enabled
	if slim_enabled:
		static_enabled=true
		static_button.text="Statik GPU: açık"
	_apply_material()
	slim_button.text="GPU hafif shader: açık" if slim_enabled else "GPU hafif shader: kapalı"

func start() -> void:
	super.start()
	if running and is_instance_valid(slim_button):
		slim_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(slim_button):
		slim_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	if not _build_atlas() or not _build_surface():
		push_error("STOCK_GRASS_FAIL slim resource guard")
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	static_enabled=true
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5)]
	for mode in range(6):
		albedo_only=mode>=4
		atlas_enabled=mode%2==1
		surface_enabled=mode>=2 and mode<4
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			slim_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			slim_enabled=true
			_apply_material()
			await _settle()
			var candidate:=await _image()
			var diff:=_diff(original,candidate)
			diff["mode"]=mode
			diff["applied"]=slim_applied
			print("STOCK_SLIM_VISUAL ",JSON.stringify(diff))
			if int(diff.get("max_delta",999))>1 or not slim_applied:
				push_error("STOCK_GRASS_FAIL slim shader mismatch")
				get_tree().quit(1)
				return
	slim_enabled=false
	albedo_only=false
	atlas_enabled=false
	surface_enabled=false
	_apply_material()
	print("STOCK_SLIM_READY")
	panel.show()
	stick.show()
	await super._smoke()
