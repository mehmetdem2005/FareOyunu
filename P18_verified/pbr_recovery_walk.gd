extends "res://native_walk.gd"
const Grass=preload("res://grass_ground.gdshader")
const AlbedoOnly=preload("res://grass_albedo_only.gdshader")
var albedo_only:=false
var uncapped:=false
var original_vsync: int
var cap_button: Button
var material_button: Button
const ROOT="res://grass_ground/runtime/"
var grass_arm: Texture2D
var grass_shader: Shader
func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	camera.far=160.0
	original_vsync=DisplayServer.window_get_vsync_mode()
	terrain.mesh_lods=4
	terrain.set_meta("stock_native_mode",3)
	var alb:=_load_map("albedo_height.png",false)
	var nrm:=_load_map("normal_rough.png",true)
	if not _defer_grass_arm():
		_ensure_grass_arm()
	if alb==null or nrm==null or (not _defer_grass_arm() and grass_arm==null):
		push_error("STOCK_GRASS_FAIL missing PBR data")
		get_tree().quit(1)
		return
	var asset:=Terrain3DTextureAsset.new()
	asset.name="Poly Haven Grass Ground 1K"
	asset.albedo_texture=alb
	asset.normal_texture=nrm
	asset.uv_scale=0.8
	asset.normal_depth=1.0
	terrain.assets.set_texture_asset(0,asset)
	profile_choice.hide()
	diagnostic_button.hide()
	moving_button.hide()
	native_button.hide()
	render_button.hide()
	material_button=_button(render_button.get_parent(),"Yalnız albedoya geç",_toggle_material)
	cap_button=_button(render_button.get_parent(),"FPS sınırını kaldır",_toggle_cap)
	_apply_material()
	if OS.get_environment("STOCK_GRASS_SMOKE")=="1":
		_smoke.call_deferred()

func _apply_material() -> void:
	var selected: Shader=AlbedoOnly if albedo_only else Grass
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	if not albedo_only:
		_bind_grass_arm()
		terrain.material.set_shader_param("grass_depth_m",0.012)
	shader_guard={"ok":true,"profile":"grass_ground_albedo_only" if albedo_only else "grass_ground_pbr_all_maps","shader_sha256":selected.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"native_tile_strips":false}
	status.text="Grass Ground 1K · 160 m / 4 LOD\n"+("Yalnız albedo · normal, roughness map, AO, metallic map ve parallax kapalı" if albedo_only else "Tam PBR · tüm haritalar açık")
	if is_instance_valid(material_button):
		material_button.text="Tam PBR'ye geç" if albedo_only else "Yalnız albedoya geç"

func start() -> void:
	if running or native_active or diagnostic.active:
		return
	shader_guard["actual_fps_cap"]=Engine.max_fps
	shader_guard["vsync_mode"]=DisplayServer.window_get_vsync_mode()
	shader_guard["actual_shader_sha256"]=terrain.material.shader_override.code.sha256_text()
	super.start()
	if running:
		material_button.disabled=true
		cap_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(material_button):
		material_button.disabled=false
	if is_instance_valid(cap_button):
		cap_button.disabled=false

func _toggle_material() -> void:
	if running or native_active or diagnostic.active:
		return
	albedo_only=not albedo_only
	_apply_material()

func _toggle_cap() -> void:
	if running or native_active or diagnostic.active:
		return
	uncapped=not uncapped
	Engine.max_fps=0 if uncapped else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if uncapped else original_vsync)
	shader_guard["uncapped_requested"]=uncapped
	shader_guard["vsync_mode"]=DisplayServer.window_get_vsync_mode()
	cap_button.text="60 FPS sınırı" if uncapped else "FPS sınırını kaldır"
	status.text=("FPS sınırı kaldırıldı" if uncapped else "60 FPS sınırı etkin")+" · VSync: "+str(DisplayServer.window_get_vsync_mode())

func _defer_grass_arm() -> bool:
	return false

func _ensure_grass_arm() -> Texture2D:
	if not is_instance_valid(grass_arm):
		grass_arm=_load_map("ao_rough_metal.png",false)
	return grass_arm

func _bind_grass_arm() -> void:
	if _defer_grass_arm():
		return
	var arm := _ensure_grass_arm()
	if arm == null:
		push_error("STOCK_GRASS_FAIL missing fallback PBR data")
		return
	terrain.material.set_shader_param("grass_arm",arm)

func _load_map(filename: String, normal: bool) -> Texture2D:
	var im:=Image.load_from_file(ROOT+filename)
	if im==null or im.is_empty() or im.get_size()!=Vector2i(1024,1024):
		return null
	im.generate_mipmaps(normal)
	return ImageTexture.create_from_image(im)

func _smoke() -> void:
	# Launch check, not FPS benchmark. Compile both selectable shaders.
	for mode in [false,true,false]:
		albedo_only=mode
		_apply_material()
		await _settle()
		var im:=await _image()
		var prim:=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		if im.is_empty() or prim<10000 or terrain.assets.get_texture_count()!=1:
			push_error("STOCK_GRASS_FAIL visible terrain")
			get_tree().quit(1)
			return
		im.save_png("res://grass_albedo_preview.png" if mode else "res://grass_ground_preview.png")
		print("STOCK_GRASS_MODE_OK ",shader_guard.profile," primitives=",prim)
	print("STOCK_GRASS_READY far=",camera.far," lods=",terrain.mesh_lods," spacing=",terrain.vertex_spacing)
	get_tree().quit()
