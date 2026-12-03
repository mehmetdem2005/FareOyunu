extends "res://native_server_reuse_walk.gd"

const P8ControlGuard = preload("res://p8_control_guard.gd")

const StaticPBR=preload("res://static_rf_pbr.gdshader")
const StaticAlbedo=preload("res://static_rf_albedo.gdshader")
var static_button: Button
var static_verified: Dictionary={}
var static_enabled:=false

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	static_verified=_verify_static()
	static_enabled=static_verified.get("ok",false)
	static_button=_button(render_button.get_parent(),"Statik GPU: açık" if static_enabled else "Statik GPU: kapalı",_toggle_static)
	static_button.disabled=not static_verified.get("ok",false)
	_apply_material()
	print("STOCK_STATIC_GUARD ",JSON.stringify(static_verified))

func _verify_static() -> Dictionary:
	if Engine.is_editor_hint() or terrain.data.get_region_count()!=16 or terrain.region_size!=512 or terrain.tessellation_level!=0 or terrain.vertex_spacing!=0.25 or terrain.material.world_background!=Terrain3DMaterial.NONE:
		return {"ok":false,"reason":"immutable finite zero-tessellation fixture required"}
	var fixture_result: Variant = P8ControlGuard.verified_fixture(terrain.data)
	if fixture_result is Dictionary:
		fixture_result["cached_control"] = true
		return fixture_result
	var checked:=0
	for z in range(4):
		for x in range(4):
			var region: Terrain3DRegion=terrain.data.get_region(Vector2i(x,z))
			if region==null or region.control_map==null or region.control_map.get_format()!=Image.FORMAT_RF:
				return {"ok":false,"reason":"missing RF control"}
			var raw:=region.control_map.get_data().to_int32_array()
			if raw.size()!=512*512:
				return {"ok":false,"reason":"control size"}
			for bits in raw:
				if (bits & 4)!=0:
					return {"ok":false,"reason":"hole found"}
			checked+=raw.size()
	return {"ok":true,"samples":checked}

func _apply_material() -> void:
	if not static_enabled:
		super._apply_material()
		return
	var selected: Shader=StaticAlbedo if albedo_only else StaticPBR
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	if not albedo_only:
		_bind_grass_arm()
		terrain.material.set_shader_param("grass_depth_m",0.012)
	shader_guard={"ok":true,"profile":"grass_ground_albedo_only" if albedo_only else "grass_ground_pbr_all_maps","shader_sha256":selected.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"static_rf":true,"static_guard":static_verified.duplicate(true)}
	status.text="1K · statik GPU · "+("Albedo" if albedo_only else "Tam PBR")
	if is_instance_valid(material_button):
		material_button.text="Tam PBR'ye geç" if albedo_only else "Yalnız albedoya geç"

func _toggle_static() -> void:
	if running or native_active or diagnostic.active or not static_verified.get("ok",false):
		return
	static_enabled=not static_enabled
	_apply_material()
	static_button.text="Statik GPU: açık" if static_enabled else "Statik GPU: kapalı"

func start() -> void:
	super.start()
	if running and is_instance_valid(static_button):
		static_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(static_button):
		static_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	if not static_verified.get("ok",false):
		push_error("STOCK_GRASS_FAIL static guard")
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5)]
	for mode in [false,true]:
		albedo_only=mode
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			static_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			static_enabled=true
			_apply_material()
			await _settle()
			var candidate:=await _image()
			var diff:=_diff(original,candidate)
			print("STOCK_STATIC_VISUAL ",JSON.stringify(diff))
			if int(diff.get("max_delta",999))>1:
				push_error("STOCK_GRASS_FAIL static visual mismatch")
				get_tree().quit(1)
				return
	panel.show()
	stick.show()
	albedo_only=false
	static_enabled=true
	_apply_material()
	print("STOCK_STATIC_READY samples=",static_verified.samples)
	await super._smoke()
