extends "res://slim_shader_walk.gd"

const ExactStatic=preload("res://pbr_exact_static.gdshader")
const ExactAtlas=preload("res://pbr_exact_atlas.gdshader")
const EXACT_ROOT="res://grass_ground/pbr_exact/"
var exact_enabled:=false
var exact_applied:=false
var exact_button: Button
var exact_info: Dictionary={}

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	exact_button=_button(render_button.get_parent(),"PBR hızlı: kapalı",_toggle_exact)
	# New package starts with the fully featured candidate. If any resource
	# fails its guard, leave the original full PBR material untouched.
	if static_verified.get("ok",false) and _build_surface():
		exact_enabled=true
		static_enabled=true
		surface_enabled=true
		albedo_only=false
		surface_button.text="PBR tek yüzey: açık"
		_apply_material()
		exact_button.text="PBR hızlı: açık"
	else:
		exact_button.disabled=true

func _build_surface() -> bool:
	if is_instance_valid(surface_texture):
		return true
	if not static_verified.get("ok",false) or RenderingServer.get_current_rendering_method()!="mobile" or terrain.assets.get_texture_count()!=1:
		return false
	var rd:=RenderingServer.get_rendering_device()
	if rd==null or not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
		return false
	var path:=EXACT_ROOT+"surface.res"
	var decoded: Variant=JSON.parse_string(FileAccess.get_file_as_string(EXACT_ROOT+"manifest.json"))
	if not decoded is Dictionary:
		return false
	var m: Dictionary=decoded
	if not m.get("all_mips_verified",false) or float(m.get("metal_constant",-1))!=0.0 or int(m.get("bytes",0))!=5592404:
		return false
	if FileAccess.get_sha256(path)!=m.get("surface_sha256","") or FileAccess.get_sha256(ROOT+"normal_rough.png")!=m.get("normal_sha256","") or FileAccess.get_sha256(ROOT+"ao_rough_metal.png")!=m.get("arm_sha256",""):
		return false
	var image:=ResourceLoader.load(path,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
	if image==null or image.get_format()!=Image.FORMAT_RGBA8 or image.get_size()!=Vector2i(1024,1024) or not image.has_mipmaps():
		return false
	var tex:=ImageTexture.create_from_image(image)
	if tex==null or not tex.get_rid().is_valid():
		return false
	surface_texture=tex
	surface_info={"ok":true,"codec":"raw","bytes":5592404,"metal_constant":0.0,"all_mips_verified":true,"fragment_fetches":3,"offline_baked":true}
	exact_info=m
	print("STOCK_RAW_SURFACE_READY ",JSON.stringify(surface_info))
	return true

func _apply_material() -> void:
	exact_applied=false
	if not exact_enabled or not static_enabled or not surface_enabled or albedo_only or not is_instance_valid(surface_texture):
		super._apply_material()
		shader_guard["exact_pbr"]=false
		return
	var use_atlas:=atlas_enabled and is_instance_valid(atlas_texture)
	var selected: Shader=ExactAtlas if use_atlas else ExactStatic
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("raw_surface",surface_texture)
	if use_atlas:
		terrain.material.set_shader_param("dense_rf_atlas",atlas_texture)
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	terrain.material.set_shader_param("grass_depth_m",0.012)
	exact_applied=true
	shader_guard={"ok":true,"profile":"grass_ground_pbr_all_maps","shader_sha256":grass_shader.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"static_rf":true,"dense_atlas":use_atlas,"raw_surface":true,"slim_shader":true,"matte_albedo":false,"exact_pbr":true,"surface_info":surface_info.duplicate(true),"parallax_zero_skip":true}
	status.text="Tam PBR hızlı · bütün haritalar · aynı parallax"
	if is_instance_valid(material_button):
		material_button.text="Yalnız albedoya geç"

func _toggle_exact() -> void:
	if running or native_active or diagnostic.active:
		return
	if not exact_enabled and not _build_surface():
		status.text="PBR hızlı kaynak doğrulaması başarısız."
		return
	exact_enabled=not exact_enabled
	surface_enabled=exact_enabled
	if exact_enabled:
		static_enabled=true
		albedo_only=false
		static_button.text="Statik GPU: açık"
	surface_button.text="PBR tek yüzey: açık" if surface_enabled else "PBR tek yüzey: kapalı"
	exact_button.text="PBR hızlı: açık" if exact_enabled else "PBR hızlı: kapalı"
	_apply_material()

func _toggle_surface() -> void:
	if running or native_active or diagnostic.active:
		return
	if exact_enabled:
		exact_enabled=false
		exact_button.text="PBR hızlı: kapalı"
	super._toggle_surface()

func _toggle_static() -> void:
	if running or native_active or diagnostic.active:
		return
	exact_enabled=false
	exact_button.text="PBR hızlı: kapalı"
	super._toggle_static()

func start() -> void:
	super.start()
	if running and is_instance_valid(exact_button):
		exact_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(exact_button):
		exact_button.disabled=not is_instance_valid(surface_texture)

func _smoke() -> void:
	if not _build_surface() or not _build_atlas():
		push_error("STOCK_GRASS_FAIL exact PBR resource guard")
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	static_enabled=true
	albedo_only=false
	slim_enabled=false
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(256,256,PI*.25),Vector3(3,3,PI)]
	for use_atlas in [false,true]:
		atlas_enabled=use_atlas
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			exact_enabled=false
			surface_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			exact_enabled=true
			surface_enabled=true
			_apply_material()
			await _settle()
			var candidate:=await _image()
			var diff:=_diff(original,candidate)
			diff["atlas"]=use_atlas
			print("STOCK_EXACT_PBR_VISUAL ",JSON.stringify(diff))
			if int(diff.get("max_delta",999))>1 or not exact_applied:
				push_error("STOCK_GRASS_FAIL exact PBR visual mismatch")
				get_tree().quit(1)
				return
	exact_enabled=false
	surface_enabled=false
	atlas_enabled=false
	_apply_material()
	print("STOCK_EXACT_PBR_READY")
	panel.show()
	stick.show()
	await super._smoke()
