extends "res://native_walk.gd"
const General=preload("res://optimized_general.gdshader")
const SinglePBR=preload("res://optimized_single.gdshader")
const ConstantPBR=preload("res://optimized_constant.gdshader")
const FlatCoefficients=preload("res://optimized_flat_coefficients.gdshader")
var use_flat_coefficients:=true
var watched_assets: Terrain3DAssets
var installed_shader: Shader
var optimized_path:="general"
var optimized_active:=false

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	camera.far=160.0
	terrain.mesh_lods=4
	terrain.set_meta("stock_native_mode",3)
	profile_choice.set_item_text(0,"Mobil optimize PBR · 160 m / 4 LOD")
	_install_optimized(true)
	_button(render_button.get_parent(),"PBR: yeni / önceki",_toggle_coefficients)
	if OS.get_environment("STOCK_OPTIMIZED_SMOKE")=="1":
		_smoke.call_deferred()

func _constant_texture(tex: Texture2D) -> bool:
	if tex==null:
		return false
	# Limit inspection to tiny in-memory textures. No full-size texture readback.
	if tex.get_width()>16 or tex.get_height()>16:
		return false
	var im:=tex.get_image()
	if im==null or im.is_empty() or im.get_format()!=Image.FORMAT_RGBA8:
		return false
	var data:=im.get_data()
	if data.size()<4 or data.size()%4!=0:
		return false
	for i in range(4,data.size()):
		if data[i]!=data[i%4]:
			return false
	return true

func _watch_assets() -> void:
	if is_instance_valid(watched_assets) and watched_assets.textures_changed.is_connected(_assets_changed):
		watched_assets.textures_changed.disconnect(_assets_changed)
	watched_assets=terrain.assets
	if is_instance_valid(watched_assets):
		watched_assets.textures_changed.connect(_assets_changed)

func _install_optimized(specialize: bool) -> void:
	var selected: Shader=General
	optimized_path="general"
	if specialize and is_instance_valid(terrain.assets) and terrain.assets.get_texture_count()==1:
		var asset: Terrain3DTextureAsset=terrain.assets.get_texture_asset(0)
		if is_instance_valid(asset):
			selected=SinglePBR
			optimized_path="single_pbr"
			if _constant_texture(asset.albedo_texture) and _constant_texture(asset.normal_texture):
				selected=FlatCoefficients if use_flat_coefficients else ConstantPBR
				optimized_path="constant_pbr"
	_render_shader(selected)
	installed_shader=terrain.material.shader_override
	optimized_active=true
	_watch_assets()
	shader_guard={"ok":true,"profile":"optimized_"+optimized_path,"shader_sha256":selected.code.sha256_text()}
	status.text="Mobil optimize PBR · "+optimized_path+(" / flat coeff" if use_flat_coefficients and optimized_path=="constant_pbr" else "")+" · 160 m / 4 LOD"
	print("STOCK_OPTIMIZED_PATH ",optimized_path)

func _toggle_coefficients() -> void:
	if native_active or running or diagnostic.active:
		return
	use_flat_coefficients=not use_flat_coefficients
	_install_optimized(true)

func _assets_changed() -> void:
	# Fail safe immediately on edits, even on a replacement one-slot texture.
	# The general shader supports arbitrary slot counts and real texture sampling.
	if optimized_active and is_instance_valid(terrain) and terrain.material.shader_override==installed_shader:
		_install_optimized(false)

func _process(delta: float) -> void:
	if optimized_active and is_instance_valid(terrain) and terrain.material.shader_override==installed_shader and terrain.assets!=watched_assets:
		_install_optimized(false)
	super._process(delta)

func _profile_changed(index: int) -> void:
	optimized_active=false
	super._profile_changed(index)
	if not native_active and not running and index==0 and is_instance_valid(camera):
		camera.far=160.0
		terrain.mesh_lods=4
		terrain.set_meta("stock_native_mode",3)
		_install_optimized(true)

func _smoke() -> void:
	# Launch/package check only, not a benchmark or FPS gate.
	await _settle()
	if optimized_path!="constant_pbr":
		push_error("STOCK_OPTIMIZED_FAIL constant path not selected")
		get_tree().quit(1)
		return
	# Compile the general and real-texture single variants once for packaging.
	for selected in [General,SinglePBR,ConstantPBR]:
		_render_shader(selected)
		await _settle()
	_install_optimized(true)
	await _settle()
	var im:=await _image()
	var primitives:=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if im.is_empty() or primitives<10000:
		push_error("STOCK_OPTIMIZED_FAIL missing visible terrain")
		get_tree().quit(1)
		return
	print("STOCK_OPTIMIZED_READY path=",optimized_path," far=",camera.far," lods=",terrain.mesh_lods," spacing=",terrain.vertex_spacing," primitives=",primitives)
	get_tree().quit()
