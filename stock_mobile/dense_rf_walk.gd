extends "res://static_rf_walk.gd"

const AtlasPBR=preload("res://dense_rf_pbr.gdshader")
const AtlasAlbedo=preload("res://dense_rf_albedo.gdshader")
var atlas_enabled:=false
var atlas_texture: ImageTexture
var atlas_button: Button
var atlas_info: Dictionary={}

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	atlas_button=_button(render_button.get_parent(),"RF atlas: kapalı",_toggle_atlas)
	atlas_button.disabled=not static_verified.get("ok",false)
	# Do not choose a faster-looking architecture merely because supported.
	# The already verified static shader remains the default.

func _build_atlas() -> bool:
	if is_instance_valid(atlas_texture):
		return true
	if not static_verified.get("ok",false):
		return false
	var rd:=RenderingServer.get_rendering_device()
	if rd==null or not rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R32_SFLOAT,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT):
		atlas_info={"ok":false,"reason":"RF sampling unavailable"}
		return false
	var region_map: PackedInt32Array=terrain.data.get_region_map()
	if region_map.size()!=1024:
		atlas_info={"ok":false,"reason":"unexpected map size"}
		return false
	# Require exactly the 16 real regions and no editor dummy or extra regions.
	var seen: Dictionary={}
	for z in range(32):
		for x in range(32):
			var layer: int=region_map[z*32+x]
			if x>=16 and x<20 and z>=16 and z<20:
				if layer<1 or layer>16 or seen.has(layer):
					atlas_info={"ok":false,"reason":"invalid region mapping"}
					return false
				seen[layer]=true
			elif layer!=0:
				atlas_info={"ok":false,"reason":"non-dense map"}
				return false
	var image:=Image.create(2048,2048,false,Image.FORMAT_RF)
	if image==null or image.is_empty():
		return false
	var rect:=Rect2i(0,0,512,512)
	for z in range(4):
		for x in range(4):
			var region: Terrain3DRegion=terrain.data.get_region(Vector2i(x,z))
			if region==null or region.height_map==null or region.height_map.get_format()!=Image.FORMAT_RF or region.height_map.get_size()!=Vector2i(512,512):
				atlas_info={"ok":false,"reason":"invalid RF source"}
				return false
			image.blit_rect(region.height_map,rect,Vector2i(x*512,z*512))
	# Compare every float32 byte, including each region seam.
	for z in range(4):
		for x in range(4):
			var region: Terrain3DRegion=terrain.data.get_region(Vector2i(x,z))
			var crop:=image.get_region(Rect2i(x*512,z*512,512,512))
			if crop.get_data()!=region.height_map.get_data():
				atlas_info={"ok":false,"reason":"RF byte mismatch"}
				return false
	var tex:=ImageTexture.create_from_image(image)
	if tex==null or not tex.get_rid().is_valid() or tex.get_width()!=2048 or tex.get_height()!=2048 or tex.get_format()!=Image.FORMAT_RF:
		atlas_info={"ok":false,"reason":"atlas upload failed"}
		return false
	atlas_texture=tex
	atlas_info={"ok":true,"samples":4194304,"bytes":16777216,"format":"R32_SFLOAT","exact_source_bytes":true}
	print("STOCK_DENSE_RF_READY ",JSON.stringify(atlas_info))
	return true

func _apply_material() -> void:
	if not atlas_enabled or not static_enabled or not is_instance_valid(atlas_texture):
		super._apply_material()
		shader_guard["dense_atlas"]=false
		return
	var selected: Shader=AtlasAlbedo if albedo_only else AtlasPBR
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("dense_rf_atlas",atlas_texture)
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	if not albedo_only:
		terrain.material.set_shader_param("grass_arm",grass_arm)
		terrain.material.set_shader_param("grass_depth_m",0.012)
	shader_guard={"ok":true,"profile":"grass_ground_albedo_only" if albedo_only else "grass_ground_pbr_all_maps","shader_sha256":selected.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"static_rf":true,"dense_atlas":true,"atlas_info":atlas_info.duplicate(true)}
	status.text="1K · RF atlas · "+("Albedo" if albedo_only else "Tam PBR")
	if is_instance_valid(material_button):
		material_button.text="Tam PBR'ye geç" if albedo_only else "Yalnız albedoya geç"

func _toggle_atlas() -> void:
	if running or native_active or diagnostic.active:
		return
	if not atlas_enabled and not _build_atlas():
		status.text="RF atlas desteklenmiyor; eski shader korunuyor."
		return
	atlas_enabled=not atlas_enabled
	if atlas_enabled:
		static_enabled=true
		static_button.text="Statik GPU: açık"
	_apply_material()
	atlas_button.text="RF atlas: açık" if atlas_enabled else "RF atlas: kapalı"

func _toggle_static() -> void:
	if running or native_active or diagnostic.active:
		return
	if atlas_enabled:
		atlas_enabled=false
		atlas_button.text="RF atlas: kapalı"
	super._toggle_static()

func start() -> void:
	super.start()
	if running and is_instance_valid(atlas_button):
		atlas_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(atlas_button):
		atlas_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	if not _build_atlas():
		push_error("STOCK_GRASS_FAIL dense RF guard "+str(atlas_info))
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(3,3,PI),Vector3(509,509,0)]
	for mode in [false,true]:
		albedo_only=mode
		static_enabled=true
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			atlas_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			atlas_enabled=true
			_apply_material()
			await _settle()
			var candidate:=await _image()
			var diff:=_diff(original,candidate)
			print("STOCK_DENSE_RF_VISUAL ",JSON.stringify(diff))
			if int(diff.get("max_delta",999))>1:
				push_error("STOCK_GRASS_FAIL dense RF visual mismatch")
				get_tree().quit(1)
				return
	atlas_enabled=false
	albedo_only=false
	_apply_material()
	panel.show()
	stick.show()
	await super._smoke()
