extends "res://dense_rf_walk.gd"

const PackedStatic=preload("res://raw_surface_static.gdshader")
const PackedAtlas=preload("res://raw_surface_atlas.gdshader")
var surface_enabled:=false
var surface_texture: ImageTexture
var surface_info: Dictionary={}
var surface_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	surface_button=_button(render_button.get_parent(),"PBR tek yüzey: kapalı",_toggle_surface)
	surface_button.disabled=not static_verified.get("ok",false)

func _build_surface() -> bool:
	if is_instance_valid(surface_texture):
		return true
	if not static_verified.get("ok",false) or RenderingServer.get_current_rendering_method()!="mobile":
		return false
	if terrain.assets.get_texture_count()!=1:
		return false
	var asset: Terrain3DTextureAsset=terrain.assets.get_texture_asset(0)
	if asset==null or asset.normal_texture==null or _ensure_grass_arm()==null:
		return false
	var normal_image:=asset.normal_texture.get_image()
	var arm_image:=grass_arm.get_image()
	if normal_image==null or arm_image==null or normal_image.is_empty() or arm_image.is_empty():
		return false
	if normal_image.get_size()!=Vector2i(1024,1024) or arm_image.get_size()!=normal_image.get_size() or not normal_image.has_mipmaps() or not arm_image.has_mipmaps():
		return false
	# Use existing generated mip levels. Do not regenerate or renormalize
	# the packed channels, and do not compress either image.
	normal_image.convert(Image.FORMAT_RGBA8)
	arm_image.convert(Image.FORMAT_RGBA8)
	var n:=normal_image.get_data()
	var a:=arm_image.get_data()
	if n.is_empty() or n.size()!=a.size() or n.size()%4!=0:
		return false
	var metal:int=a[2]
	var packed:=n.duplicate()
	for i in range(0,n.size(),4):
		if a[i+2]!=metal:
			surface_info={"ok":false,"reason":"varying metallic; original PBR retained"}
			return false
		packed[i+2]=a[i]
	var image:=Image.create_from_data(1024,1024,true,Image.FORMAT_RGBA8,packed)
	if image==null or image.is_empty() or image.get_data()!=packed:
		return false
	var tex:=ImageTexture.create_from_image(image)
	if tex==null or not tex.get_rid().is_valid() or tex.get_format()!=Image.FORMAT_RGBA8:
		return false
	surface_texture=tex
	surface_info={"ok":true,"codec":"raw","bytes":packed.size(),"metal_constant":float(metal)/255.0,"all_mips_verified":true,"fragment_fetches":3}
	print("STOCK_RAW_SURFACE_READY ",JSON.stringify(surface_info))
	return true

func _apply_material() -> void:
	if not surface_enabled or not static_enabled or albedo_only or not is_instance_valid(surface_texture):
		super._apply_material()
		shader_guard["raw_surface"]=false
		return
	var use_atlas:=atlas_enabled and is_instance_valid(atlas_texture)
	var selected: Shader=PackedAtlas if use_atlas else PackedStatic
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("raw_surface",surface_texture)
	terrain.material.set_shader_param("raw_metal_constant",surface_info.metal_constant)
	if use_atlas:
		terrain.material.set_shader_param("dense_rf_atlas",atlas_texture)
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	terrain.material.set_shader_param("grass_depth_m",0.012)
	shader_guard={"ok":true,"profile":"grass_ground_pbr_all_maps","shader_sha256":selected.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"static_rf":true,"dense_atlas":use_atlas,"raw_surface":true,"surface_info":surface_info.duplicate(true)}
	status.text="Tam PBR · tek yüzey · "+("RF atlas" if use_atlas else "RF bölgeler")
	if is_instance_valid(material_button):
		material_button.text="Yalnız albedoya geç"

func _toggle_surface() -> void:
	if running or native_active or diagnostic.active:
		return
	if not surface_enabled and not _build_surface():
		status.text="Yüzey paketi kullanılamıyor; orijinal PBR korundu."
		return
	surface_enabled=not surface_enabled
	if surface_enabled:
		static_enabled=true
		albedo_only=false
		static_button.text="Statik GPU: açık"
	_apply_material()
	surface_button.text="PBR tek yüzey: açık" if surface_enabled else "PBR tek yüzey: kapalı"

func _toggle_static() -> void:
	if running or native_active or diagnostic.active:
		return
	if surface_enabled:
		surface_enabled=false
		surface_button.text="PBR tek yüzey: kapalı"
	super._toggle_static()

func start() -> void:
	super.start()
	if running and is_instance_valid(surface_button):
		surface_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(surface_button):
		surface_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	if not _build_surface() or not _build_atlas():
		push_error("STOCK_GRASS_FAIL raw surface guard "+str(surface_info))
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	albedo_only=false
	static_enabled=true
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(256,256,PI*.25)]
	for use_atlas in [false,true]:
		atlas_enabled=use_atlas
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			surface_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			surface_enabled=true
			_apply_material()
			await _settle()
			var candidate:=await _image()
			var diff:=_diff(original,candidate)
			print("STOCK_RAW_SURFACE_VISUAL ",JSON.stringify(diff))
			if int(diff.get("max_delta",999))>1:
				push_error("STOCK_GRASS_FAIL raw surface visual mismatch")
				get_tree().quit(1)
				return
	surface_enabled=false
	atlas_enabled=false
	_apply_material()
	panel.show()
	stick.show()
	await super._smoke()
