extends "res://native_walk.gd"
const PackedPBR=preload("res://native_pbr_cache.gdshader")
const PackedAlbedo=preload("res://native_pbr_cache_albedo.gdshader")
const ROOT="res://grass_ground/portable/"
var material_button: Button
var codec_button: Button
var cap_button: Button
var albedo_only:=false
var prefer_raw:=false
var uncapped:=false
var selected_codec:="raw"
var manifest: Dictionary={}
var maps: Dictionary={}
var original_vsync: int
var constant_metal_shader: Shader
var cache_button: Button
var cache_requested:=true

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	camera.far=160.0
	# Setting the LOD count rebuilds the native meshes. Metadata must exist
	# before that rebuild, not after it.
	terrain.set_meta("mobile_tile_strips",true)
	terrain.mesh_lods=4
	terrain.set_meta("stock_native_mode",3)
	original_vsync=DisplayServer.window_get_vsync_mode()
	var decoded: Variant=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"manifest.json"))
	if not decoded is Dictionary:
		_fail("missing portable manifest")
		return
	manifest=decoded
	# Compile a genuinely constant-metal shader once when all mip texels
	# have been verified by the offline baker. No dynamic sampler branch.
	if not manifest.get("metal_varies",true):
		constant_metal_shader=Shader.new()
		constant_metal_shader.code=PackedPBR.code.replace("METALLIC=portable_metal_varies?textureGrad(portable_metal,tuv,dx,dy).b:portable_metal_constant;","METALLIC=portable_metal_constant;")
	profile_choice.hide()
	diagnostic_button.hide()
	moving_button.hide()
	native_button.hide()
	render_button.hide()
	material_button=_button(render_button.get_parent(),"Yalnız Albedo",_toggle_material)
	codec_button=_button(render_button.get_parent(),"Ham dokuya geç",_toggle_codec)
	cap_button=_button(render_button.get_parent(),"FPS sınırını kaldır",_toggle_cap)
	cache_button=_button(render_button.get_parent(),"Vertex cache: açık",_toggle_cache)
	if not _install():
		# The original grass project stays available if packaged texture data
		# is incomplete or invalid. No attempt to upload unsupported codecs.
		status.text="PBR verisi okunamadı; güvenli temel arazi. Eski Grass sahnesini aç."
		push_error("STOCK_PORTABLE_FAIL no valid portable texture set")
		if OS.get_environment("STOCK_PORTABLE_SMOKE")=="1":
			get_tree().quit(1)
		return
	if OS.get_environment("STOCK_PORTABLE_SMOKE")=="1":
		_smoke.call_deferred()

func _fail(reason: String) -> void:
	push_error("STOCK_PORTABLE_FAIL "+reason)
	get_tree().quit(1)

func _supported(codec: String) -> bool:
	if codec=="raw":
		return true
	var rd:=RenderingServer.get_rendering_device()
	if rd==null:
		return false
	var linear:=RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK if codec=="astc" else RenderingDevice.DATA_FORMAT_ETC2_R8G8B8A8_UNORM_BLOCK
	var srgb:=RenderingDevice.DATA_FORMAT_ASTC_4x4_SRGB_BLOCK if codec=="astc" else RenderingDevice.DATA_FORMAT_ETC2_R8G8B8A8_SRGB_BLOCK
	return rd.texture_is_format_supported_for_usage(linear,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT) and rd.texture_is_format_supported_for_usage(srgb,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT)

func _load_set(codec: String) -> Dictionary:
	var result: Dictionary={}
	var keys: Array[String]=["albedo"]
	if not albedo_only:
		keys.append("surface")
		if manifest.get("metal_varies",true):
			keys.append("metal")
	for key in keys:
		var path:=ROOT+codec+"_"+key+".res"
		if not ResourceLoader.exists(path):
			return {}
		# Reuse current GPU texture on material changes, not a new upload.
		if codec==selected_codec and maps.has(key) and is_instance_valid(maps[key]):
			result[key]=maps[key]
			continue
		var im:=ResourceLoader.load(path,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
		if im==null or im.is_empty() or im.get_size()!=Vector2i(1024,1024) or not im.has_mipmaps():
			return {}
		var fmt:=Image.FORMAT_RGBA8
		if codec=="astc":
			fmt=Image.FORMAT_ASTC_4x4
		elif codec=="etc2":
			fmt=Image.FORMAT_ETC2_RGBA8
		if im.get_format()!=fmt:
			return {}
		var tex:=ImageTexture.create_from_image(im)
		if tex==null or not tex.get_rid().is_valid() or tex.get_width()!=1024:
			return {}
		result[key]=tex
	return result

func _install() -> bool:
	var candidates: Array[String]=[]
	if not prefer_raw:
		candidates.append("astc")
		candidates.append("etc2")
	candidates.append("raw")
	var next: Dictionary={}
	for codec in candidates:
		if not manifest.get("formats",[]).has(codec) or not _supported(codec):
			continue
		next=_load_set(codec)
		if not next.is_empty():
			selected_codec=codec
			break
	if next.is_empty():
		return false
	var selected: Shader=PackedAlbedo if albedo_only else (constant_metal_shader if constant_metal_shader!=null else PackedPBR)
	_render_shader(selected)
	terrain.material.set_shader_param("portable_albedo_height",next["albedo"])
	if not albedo_only:
		terrain.material.set_shader_param("portable_normal_rough_ao",next["surface"])
		if constant_metal_shader==null:
			terrain.material.set_shader_param("portable_metal_varies",manifest.get("metal_varies",true))
		terrain.material.set_shader_param("portable_metal_constant",float(manifest.get("metal_constant",0.0)))
		if next.has("metal"):
			terrain.material.set_shader_param("portable_metal",next["metal"])
	maps=next
	shader_guard={"ok":true,"profile":"portable_albedo" if albedo_only else "portable_pbr","codec":selected_codec,"metal_varies":manifest.get("metal_varies",true),"shader_sha256":selected.code.sha256_text(),"uncapped_requested":uncapped,"vsync_mode":DisplayServer.window_get_vsync_mode()}
	status.text="1K · "+selected_codec+" · "+("Albedo" if albedo_only else "PBR tüm kanallar")+" · "+("Sınırsız FPS" if uncapped else "60 FPS")
	material_button.text="Tam PBR" if albedo_only else "Yalnız Albedo"
	codec_button.text="Otomatik sıkıştırma" if prefer_raw else "Ham dokuya geç"
	cap_button.text="60 FPS sınırı" if uncapped else "FPS sınırını kaldır"
	print("STOCK_PORTABLE_MODE ",JSON.stringify(shader_guard))
	return true

func _busy() -> bool:
	return running or native_active or diagnostic.active

func _toggle_material() -> void:
	if _busy():
		return
	albedo_only=not albedo_only
	if not _install():
		albedo_only=not albedo_only
		status.text="Malzeme değiştirilemedi; önceki geçerli malzeme korunuyor."

func _toggle_codec() -> void:
	if _busy():
		return
	prefer_raw=not prefer_raw
	if not _install():
		prefer_raw=not prefer_raw
		status.text="Doku formatı değiştirilemedi; önceki geçerli malzeme korunuyor."

func _toggle_cache() -> void:
	if _busy():
		return
	cache_requested=not cache_requested
	terrain.set_meta("mobile_tile_strips",cache_requested)
	# Same final LOD and same triangle topology. Rebuild only on explicit
	# diagnostic switch, never every frame.
	terrain.mesh_lods=5
	terrain.mesh_lods=4
	cache_button.text="Vertex cache: açık" if cache_requested else "Vertex cache: kapalı"
	status.text="Vertex sıralaması yenilendi; ölçüme yeniden başla."

func start() -> void:
	if running or native_active or diagnostic.active:
		return
	var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
	shader_guard["tile_strips_requested"]=cache_requested
	shader_guard["native_stats_start"]=stats.duplicate(true)
	super.start()

func finish() -> void:
	if running:
		var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
		shader_guard["native_stats_end"]=stats.duplicate(true)
	super.finish()

func _toggle_cap() -> void:
	if _busy():
		return
	uncapped=not uncapped
	Engine.max_fps=0 if uncapped else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if uncapped else original_vsync)
	shader_guard["uncapped_requested"]=uncapped
	shader_guard["vsync_mode"]=DisplayServer.window_get_vsync_mode()
	cap_button.text="60 FPS sınırı" if uncapped else "FPS sınırını kaldır"

func _smoke() -> void:
	for raw in [false,true]:
		prefer_raw=raw
		for mode in [false,true]:
			albedo_only=mode
			if not _install():
				_fail("smoke install")
				return
			await _settle()
			var im:=await _image()
			var prim:=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			if im.is_empty() or prim<10000:
				_fail("visible terrain")
				return
			im.save_png("res://portable_"+str(selected_codec)+"_"+("albedo" if mode else "pbr")+".png")
			print("STOCK_PORTABLE_VISIBLE ",selected_codec," ",shader_guard.profile," primitives=",prim)
	var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
	if not stats.get("tile_strips",false):
		_fail("native strip metadata not active")
		return
	print("STOCK_CACHE_READY ",JSON.stringify(stats))
	print("STOCK_PORTABLE_READY far=",camera.far," lods=",terrain.mesh_lods," spacing=",terrain.vertex_spacing)
	get_tree().quit()
