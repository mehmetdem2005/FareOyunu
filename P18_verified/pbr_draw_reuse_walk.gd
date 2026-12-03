extends "res://pbr_recovery_walk.gd"

var shader_resources: Dictionary={}
var shader_switches:=0
var shader_reuses:=0
var cache_button: Button
var strips_requested:=true

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	# The original, device-proven material and all maps remain unchanged.
	# Regenerate the same mesh topology with native tile index locality.
	terrain.set_meta("mobile_tile_strips",true)
	terrain.mesh_lods=5
	terrain.mesh_lods=4
	cache_button=_button(render_button.get_parent(),"Vertex cache: açık",_toggle_strips)
	status.text="Tam PBR · ham 1K doku · vertex cache"

func _render_shader(shader: Shader, cache: bool=false) -> bool:
	if cache:
		return super._render_shader(shader,cache)
	var key:=shader.code.sha256_text()
	var selected: Shader
	if shader_resources.has(key):
		selected=shader_resources[key]
		shader_reuses+=1
	else:
		selected=shader.duplicate() as Shader
		shader_resources[key]=selected
	# Terrain3D set_shader_override updates the internal shader itself.
	# Avoid disabling the override, which would regenerate the stock shader.
	if terrain.material.shader_override!=selected:
		terrain.material.shader_override=selected
		shader_switches+=1
	if not terrain.material.shader_override_enabled:
		terrain.material.shader_override_enabled=true
	terrain.material.set_shader_param("macro_variation_enabled",false)
	return true

func _toggle_strips() -> void:
	if running or native_active or diagnostic.active:
		return
	strips_requested=not strips_requested
	terrain.set_meta("mobile_tile_strips",strips_requested)
	terrain.mesh_lods=5
	terrain.mesh_lods=4
	cache_button.text="Vertex cache: açık" if strips_requested else "Vertex cache: kapalı"
	status.text="Vertex sırası değişti; çözünürlük ve geometri aynı."

func start() -> void:
	if running or native_active or diagnostic.active:
		return
	shader_guard["native_tile_strips"]=strips_requested
	shader_guard["native_stats_start"]=terrain.get_meta("stock_native_stats",{}).duplicate(true)
	super.start()
	if running and is_instance_valid(cache_button):
		cache_button.disabled=true

func finish() -> void:
	if running:
		shader_guard["native_stats_end"]=terrain.get_meta("stock_native_stats",{}).duplicate(true)
		shader_guard["shader_switches"]=shader_switches
		shader_guard["shader_resource_reuses"]=shader_reuses
	super.finish()
	if is_instance_valid(cache_button):
		cache_button.disabled=false

func _smoke() -> void:
	await _settle()
	var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
	if not stats.get("tile_strips",false):
		push_error("STOCK_GRASS_FAIL vertex cache inactive")
		get_tree().quit(1)
		return
	print("STOCK_RECOVERY_CACHE_READY ",JSON.stringify(stats))
	await super._smoke()
