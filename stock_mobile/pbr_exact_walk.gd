extends "res://collision_prefetch_walk.gd"

const ExactStatic=preload("res://pbr_exact_static.gdshader")
const ExactAtlas=preload("res://pbr_exact_atlas.gdshader")
const ProbeK2Static=preload("res://pbr_exact_probe_k2_static.gdshader")
const ProbeK2Atlas=preload("res://pbr_exact_probe_k2_atlas.gdshader")
const ProbeK4Static=preload("res://pbr_exact_probe_k4_static.gdshader")
const ProbeK4Atlas=preload("res://pbr_exact_probe_k4_atlas.gdshader")
const ProbeRefStatic=preload("res://slim_raw_surface_static.gdshader")
const ProbeRefAtlas=preload("res://slim_raw_surface_atlas.gdshader")
const EXACT_ROOT="res://grass_ground/pbr_exact/"
var exact_enabled:=false
var exact_applied:=false
var exact_button: Button
var exact_info: Dictionary={}
var exact_verified:=false
var exact_ci:=false
var exact_probe: Shader
var exact_variant:="k3"

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	exact_button=_button(render_button.get_parent(),"PBR hızlı: kapalı",_toggle_exact)
	# New package starts with the fully featured candidate. If any resource
	# fails its guard, leave the original full PBR material untouched.
	exact_ci=OS.get_environment("STOCK_GRASS_SMOKE")=="1"
	if static_verified.get("ok",false) and _build_surface():
		# The packed path already passed exact image checks in earlier CI.
		# Only accept the aggressive variant when this package's own smoke
		# has explicitly passed. Device retains manual original fallback.
		var marker:=FileAccess.get_file_as_string(EXACT_ROOT+"fast_path_verified.txt").strip_edges() if FileAccess.file_exists(EXACT_ROOT+"fast_path_verified.txt") else ""
		var k3_marker:="k3:"+ExactStatic.code.sha256_text()+":"+ExactAtlas.code.sha256_text()
		var k4_marker:="k4:"+ProbeK4Static.code.sha256_text()+":"+ProbeK4Atlas.code.sha256_text()
		exact_verified=marker==k3_marker or marker==k4_marker
		exact_variant="k4" if marker==k4_marker else "k3"
		exact_enabled=exact_verified
		static_enabled=true
		surface_enabled=true
		slim_enabled=true
		albedo_only=false
		surface_button.text="PBR tek yüzey: açık"
		slim_button.text="GPU hafif shader: açık"
		_apply_material()
		exact_button.text="PBR hızlı: açık" if exact_enabled else "PBR hızlı: doğrulanmadı"
		exact_button.disabled=not exact_verified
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
	# Compare the offline data against the actual original runtime mip
	# images in CI. The phone never does the per-texel verification loop.
	if OS.get_environment("STOCK_GRASS_SMOKE")=="1":
		var asset: Terrain3DTextureAsset=terrain.assets.get_texture_asset(0)
		var n:=asset.normal_texture.get_image()
		var a:=grass_arm.get_image()
		n.convert(Image.FORMAT_RGBA8)
		a.convert(Image.FORMAT_RGBA8)
		var nb:=n.get_data()
		var ab:=a.get_data()
		var pb:=image.get_data()
		if nb.size()!=pb.size() or ab.size()!=pb.size():
			return false
		for i in range(0,pb.size(),4):
			if pb[i]!=nb[i] or pb[i+1]!=nb[i+1] or pb[i+2]!=ab[i] or pb[i+3]!=nb[i+3] or ab[i+2]!=0:
				push_error("STOCK_GRASS_FAIL offline PBR mip mismatch")
				return false
		print("STOCK_EXACT_RUNTIME_MIPS bytes=",pb.size())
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
	if exact_variant=="k4":
		selected=ProbeK4Atlas if use_atlas else ProbeK4Static
	if is_instance_valid(exact_probe):
		selected=exact_probe
	_render_shader(selected)
	grass_shader=terrain.material.shader_override
	terrain.material.set_shader_param("raw_surface",surface_texture)
	terrain.material.set_shader_param("raw_metal_constant",surface_info.metal_constant)
	if use_atlas:
		terrain.material.set_shader_param("dense_rf_atlas",atlas_texture)
	terrain.material.set_shader_param("grass_uv_per_meter",0.4)
	terrain.material.set_shader_param("grass_depth_m",0.012)
	exact_applied=is_instance_valid(grass_shader) and grass_shader.code.sha256_text()==selected.code.sha256_text()
	shader_guard={"ok":true,"profile":"grass_ground_pbr_all_maps","shader_sha256":grass_shader.code.sha256_text(),"codec":"raw","uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode(),"static_rf":true,"dense_atlas":use_atlas,"raw_surface":true,"slim_shader":true,"matte_albedo":false,"exact_pbr":true,"surface_info":surface_info.duplicate(true),"parallax_zero_skip":exact_variant=="k4","height_sample_zero_skip":true,"uv_exact_reuse":false,"parallax_math_preserved":true,"exact_variant":exact_variant}
	status.text="Tam PBR hızlı · bütün haritalar · aynı parallax"
	if is_instance_valid(material_button):
		material_button.text="Yalnız albedoya geç"

func _toggle_exact() -> void:
	if running or native_active or diagnostic.active:
		return
	if not exact_verified:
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
		exact_button.disabled=not exact_verified or not is_instance_valid(surface_texture)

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
	var passed:=true
	var k4_passed:=true
	var k2_reproduced:=true
	var clone_static:=Shader.new()
	clone_static.code=ProbeRefStatic.code+"\n// independent reference control\n"
	var clone_atlas:=Shader.new()
	clone_atlas.code=ProbeRefAtlas.code+"\n// independent reference control\n"
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(256,256,PI*.25),Vector3(3,3,PI)]
	for use_atlas in [false,true]:
		atlas_enabled=use_atlas
		for pose in poses:
			_pose(pose.x,pose.y,pose.z)
			exact_enabled=false
			surface_enabled=false
			slim_enabled=false
			_apply_material()
			await _settle()
			var original:=await _image()
			surface_enabled=true
			slim_enabled=true
			_apply_material()
			await _settle()
			var packed:=await _image()
			var safe_diff:=_diff(original,packed)
			safe_diff["atlas"]=use_atlas
			print("STOCK_PACKED_DEFAULT_VISUAL ",JSON.stringify(safe_diff))
			if int(safe_diff.get("max_delta",999))>1:
				push_error("STOCK_GRASS_FAIL packed default visual mismatch")
				get_tree().quit(1)
				return
			# Same material binding path as the candidate, reference shader body.
			exact_enabled=true
			exact_probe=clone_atlas if use_atlas else clone_static
			_apply_material()
			await _settle()
			var control:=await _image()
			var control_diff:=_diff(packed,control)
			control_diff["atlas"]=use_atlas
			control_diff["applied"]=exact_applied
			print("STOCK_K3_BINDING_CONTROL ",JSON.stringify(control_diff))
			if int(control_diff.get("max_delta",999))!=0 or not exact_applied:
				push_error("STOCK_GRASS_FAIL K3 reference binding mismatch")
				get_tree().quit(1)
				return
			# Reproduce K2 in the identical frame, resources and binding path.
			exact_probe=ProbeK2Atlas if use_atlas else ProbeK2Static
			_apply_material()
			await _settle()
			var old_diff:=_diff(packed,await _image())
			old_diff["atlas"]=use_atlas
			old_diff["applied"]=exact_applied
			print("STOCK_K3_K2_REPRO ",JSON.stringify(old_diff))
			k2_reproduced=k2_reproduced and int(old_diff.get("max_delta",0))>1 and exact_applied
			# K3 skips height only; K4 skips height and zero-weight vector math.
			exact_probe=null
			for variant in ["k3","k4"]:
				exact_variant=variant
				_apply_material()
				await _settle()
				var candidate:=await _image()
				var branch_diff:=_diff(packed,candidate)
				branch_diff["atlas"]=use_atlas
				branch_diff["variant"]=variant
				print("STOCK_K3_PACKED_PARITY ",JSON.stringify(branch_diff))
				var diff:=_diff(original,candidate)
				diff["atlas"]=use_atlas
				diff["variant"]=variant
				diff["applied"]=exact_applied
				print("STOCK_EXACT_PBR_VISUAL ",JSON.stringify(diff))
				var valid: bool=int(diff.get("max_delta",999))<=1 and int(branch_diff.get("max_delta",999))<=1 and exact_applied
				if variant=="k3":
					passed=passed and valid
				else:
					k4_passed=k4_passed and valid

	exact_enabled=false
	surface_enabled=false
	slim_enabled=false
	atlas_enabled=false
	_apply_material()
	# Reject, rather than silently relax, the candidate's visual gate.
	# The verified packed path is still a valid usable package.
	print("STOCK_K3_DECISION ",JSON.stringify({"k2_reproduced_all":k2_reproduced,"k3_accepted":passed,"k4_accepted":k4_passed}))
	if passed or k4_passed:
		# Prefer the conservative K3 when both qualify; speed needs device measurement.
		exact_variant="k3" if passed else "k4"
		var f:=FileAccess.open(EXACT_ROOT+"fast_path_verified.txt",FileAccess.WRITE)
		if f==null:
			push_error("STOCK_GRASS_FAIL fast path marker")
			get_tree().quit(1)
			return
		f.store_string("k3:"+ExactStatic.code.sha256_text()+":"+ExactAtlas.code.sha256_text() if exact_variant=="k3" else "k4:"+ProbeK4Static.code.sha256_text()+":"+ProbeK4Atlas.code.sha256_text())
		f.close()
		print("STOCK_EXACT_PBR_ACCEPTED ",exact_variant)
	else:
		print("STOCK_EXACT_PBR_REJECTED")
	print("STOCK_EXACT_PBR_READY")
	panel.show()
	stick.show()
	await super._smoke()
