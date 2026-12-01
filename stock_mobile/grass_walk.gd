extends "res://native_walk.gd"
const Grass=preload("res://grass_ground.gdshader")
const ROOT="res://grass_ground/runtime/"
var grass_arm: Texture2D
var grass_shader: Shader
func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	camera.far=160.0
	terrain.mesh_lods=4
	terrain.set_meta("stock_native_mode",3)
	var alb:=_load_map("albedo_height.png",false)
	var nrm:=_load_map("normal_rough.png",true)
	grass_arm=_load_map("ao_rough_metal.png",false)
	if alb==null or nrm==null or grass_arm==null:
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
	_render_shader(Grass)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("grass_arm",grass_arm)
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	terrain.material.set_shader_param("grass_depth_m",0.012)
	shader_guard={"ok":true,"profile":"grass_ground_pbr_all_maps","shader_sha256":Grass.code.sha256_text()}
	profile_choice.hide()
	diagnostic_button.hide()
	moving_button.hide()
	native_button.hide()
	render_button.hide()
	status.text="Poly Haven Grass Ground 1K · tüm harita / 160 m\nAlbedo + GL normal + roughness + AO + metallic + parallax açık"
	if OS.get_environment("STOCK_GRASS_SMOKE")=="1":
		_smoke.call_deferred()

func _load_map(filename: String, normal: bool) -> Texture2D:
	var im:=Image.load_from_file(ROOT+filename)
	if im==null or im.is_empty() or im.get_size()!=Vector2i(1024,1024):
		return null
	im.generate_mipmaps(normal)
	return ImageTexture.create_from_image(im)

func _smoke() -> void:
	await _settle()
	var im:=await _image()
	var prim:=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	if im.is_empty() or prim<10000 or terrain.assets.get_texture_count()!=1:
		push_error("STOCK_GRASS_FAIL visible terrain")
		get_tree().quit(1)
		return
	im.save_png("res://grass_ground_preview.png")
	print("STOCK_GRASS_READY far=",camera.far," lods=",terrain.mesh_lods," spacing=",terrain.vertex_spacing," primitives=",prim)
	get_tree().quit()
