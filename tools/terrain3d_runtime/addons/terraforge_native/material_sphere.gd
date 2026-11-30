@tool
extends VBoxContainer
const CHANNELS=["albedo","normal","roughness","height","ao","metallic","detail"]
var viewport: SubViewport
var surface: ShaderMaterial
var sphere: MeshInstance3D
var packed: Array[Texture2D]=[]
var custom: Dictionary={}
var folder_loaded: String=""
var opened:=false
var display: TextureRect
var pending_values: Dictionary={}

func _ready() -> void:
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	display=TextureRect.new()
	display.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	display.mouse_filter=Control.MOUSE_FILTER_STOP
	display.custom_minimum_size=Vector2(100,100)
	display.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	display.size_flags_vertical=Control.SIZE_EXPAND_FILL
	add_child(display)
	display.gui_input.connect(_orbit)

# No secondary 3D render target exists during editor startup or terrain creation.
func _ensure_viewport() -> void:
	if is_instance_valid(viewport):
		return
	viewport=SubViewport.new()
	viewport.own_world_3d=true
	viewport.size=Vector2i(512,512)
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	# Fixed-size render target: layout changes never reallocate a Vulkan viewport.
	add_child(viewport)
	display.texture=viewport.get_texture()
	var env:=WorldEnvironment.new()
	env.environment=Environment.new()
	env.environment.background_mode=Environment.BG_COLOR
	env.environment.background_color=Color(.075,.085,.1)
	env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color=Color(.8,.85,1)
	env.environment.ambient_light_energy=.35
	env.environment.glow_enabled=false
	viewport.add_child(env)
	sphere=MeshInstance3D.new()
	var mesh:=SphereMesh.new()
	mesh.radius=.78
	mesh.height=1.56
	mesh.radial_segments=48
	mesh.rings=24
	sphere.mesh=mesh
	surface=ShaderMaterial.new()
	surface.shader=preload("res://addons/terraforge_native/material_sphere.gdshader")
	sphere.material_override=surface
	viewport.add_child(sphere)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.0
	camera.position=Vector3(0,0,3)
	viewport.add_child(camera)
	camera.current=true
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-35,-35,0)
	sun.light_energy=1.6
	sun.shadow_enabled=false
	viewport.add_child(sun)
	# Set default maps, then replay pre-open draft parameters without overwriting them.
	var queued:=pending_values.duplicate()
	pending_values.clear()
	reset_maps()
	for key in queued:
		surface.set_shader_parameter(key,queued[key])

func _orbit(event: InputEvent) -> void:
	if not opened or not is_instance_valid(sphere):
		return
	var delta:=Vector2.ZERO
	if event is InputEventScreenDrag:
		delta=event.relative
	elif event is InputEventMouseMotion and (event.button_mask&MOUSE_BUTTON_MASK_LEFT)!=0:
		delta=event.relative
	if delta!=Vector2.ZERO:
		sphere.rotation.y+=delta.x*.008
		sphere.rotation.x=clampf(sphere.rotation.x+delta.y*.008,-1.2,1.2)
		redraw()

func set_open(value: bool) -> void:
	opened=value
	if opened:
		_ensure_viewport()
		redraw()
	elif is_instance_valid(viewport):
		viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED

func redraw() -> void:
	if opened and is_instance_valid(viewport) and packed.size()==2:
		viewport.render_target_update_mode=SubViewport.UPDATE_ONCE

func load_catalog(folder: String) -> bool:
	if not opened:
		return false
	_ensure_viewport()
	if folder==folder_loaded and packed.size()==2:
		return true
	var next: Array[Texture2D]=[]
	for kind: String in ["albedo_height","normal_roughness"]:
		var im:=ResourceLoader.load(folder.path_join(kind+"_mips.res"),"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
		if im==null or im.get_size()!=Vector2i(1024,1024) or im.get_format()!=Image.FORMAT_RGBA8 or im.get_mipmap_count()!=10:
			packed.clear()
			folder_loaded=""
			viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
			return false
		next.append(ImageTexture.create_from_image(im))
	packed=next
	folder_loaded=folder
	surface.set_shader_parameter("packed_a",packed[0])
	surface.set_shader_parameter("packed_n",packed[1])
	redraw()
	return true

func set_value(key: String,value: Variant) -> void:
	if not is_instance_valid(surface):
		pending_values[key]=value
		return
	surface.set_shader_parameter(key,value)
	redraw()

func set_map(key: String,path: String) -> String:
	if not key in CHANNELS:
		return "Geçersiz kanal."
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>33554432:
		return "Dosya yok veya 32 MB sınırı aşıldı."
	file.close()
	var im:=Image.new()
	if im.load(path)!=OK or im.is_empty() or im.get_width()>2048 or im.get_height()>2048:
		return "Görsel okunamadı veya 2048 piksel sınırı aşıldı."
	if im.is_compressed() and im.decompress()!=OK:
		return "Doku çözülemedi."
	im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps(key=="normal")
	var tex:=ImageTexture.create_from_image(im)
	custom[key]=path
	set_value("map_"+key,tex)
	set_value("custom_"+key,true)
	return ""

func reset_map(key: String) -> void:
	custom.erase(key)
	if not is_instance_valid(surface):
		pending_values.erase("map_"+key)
		pending_values["custom_"+key]=false
		return
	var im:=Image.create(2,2,false,Image.FORMAT_RGBA8)
	im.fill(Color(.5,.5,1,1) if key=="normal" else Color.WHITE)
	im.generate_mipmaps(key=="normal")
	set_value("map_"+key,ImageTexture.create_from_image(im))
	set_value("custom_"+key,false)

func reset_maps() -> void:
	for key: String in CHANNELS:
		reset_map(key)
		set_value("use_"+key,key in ["albedo","normal","roughness","height"])
