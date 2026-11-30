extends Node

var status: Label
var button: Button
var running := false

func _ready() -> void:
	var ui := VBoxContainer.new()
	ui.position = Vector2(12,12)
	add_child(ui)
	status = Label.new()
	status.text = "RF GPU veri bütünlüğü testi"
	ui.add_child(status)
	button = Button.new()
	button.text = "Testi başlat"
	ui.add_child(button)
	button.pressed.connect(_run)
	if "--tf-ci" in OS.get_cmdline_user_args():
		call_deferred("_run")

func _bytes(control: bool, phase: int, layer: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(16*16*4)
	for i in range(256):
		var word: int
		if control:
			# Include arbitrary control words, including IEEE NaN/Inf patterns.
			word = (i*2654435761 + phase*97531 + layer*7919) & 0xffffffff
			if i == 0:
				word = 0x7fc01234
			elif i == 1:
				word = 0xff800000
			elif i == 2:
				word = 0x00000001
		else:
			out.encode_float(i*4, float(i-128)*0.1234567+float(phase)*0.03125+float(layer))
			continue
		out.encode_u32(i*4, word)
	return out

func _compare(image: Image, expected: PackedByteArray, format: int) -> Dictionary:
	if image == null or image.is_empty():
		return {"exact":false,"reason":"no image"}
	var actual := image.get_data()
	var different := 0
	if actual.size() == expected.size():
		for i in range(0,expected.size(),4):
			if actual.decode_u32(i) != expected.decode_u32(i):
				different += 1
	else:
		different = 256
	return {"exact":image.get_format()==format and actual==expected,"format":image.get_format(),"bytes":actual.size(),"different_words":different,"sha256":_hash(actual)}

func _hash(data: PackedByteArray) -> String:
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(data)
	return hash_context.finish().hex_encode()

func _case(control: bool, packed: bool) -> Dictionary:
	var format := Image.FORMAT_RGBA8 if packed else Image.FORMAT_RF
	var images: Array[Image] = []
	var expected: Array[PackedByteArray] = []
	for layer in range(2):
		expected.append(_bytes(control,0,layer))
		images.append(Image.create_from_data(16,16,false,format,expected[layer]))
	var rid := RenderingServer.texture_2d_layered_create(images,RenderingServer.TEXTURE_LAYERED_2D_ARRAY)
	if not rid.is_valid():
		return {"control":control,"packed":packed,"exact":false,"reason":"invalid RID"}
	await RenderingServer.frame_post_draw
	var initial: Array = []
	var cpu_initial: Array = []
	for layer in range(2):
		cpu_initial.append(_compare(images[layer],expected[layer],format))
		initial.append(_compare(RenderingServer.texture_2d_layer_get(rid,layer),expected[layer],format))
	var updated_bytes := _bytes(control,1,1)
	var updated := Image.create_from_data(16,16,false,format,updated_bytes)
	RenderingServer.texture_2d_update(rid,updated,1)
	await RenderingServer.frame_post_draw
	var cpu_updated := _compare(updated,updated_bytes,format)
	var gpu_updated := _compare(RenderingServer.texture_2d_layer_get(rid,1),updated_bytes,format)
	var other_layer := _compare(RenderingServer.texture_2d_layer_get(rid,0),expected[0],format)
	RenderingServer.free_rid(rid)
	var exact: bool = cpu_initial[0].exact and cpu_initial[1].exact and initial[0].exact and initial[1].exact and cpu_updated.exact and gpu_updated.exact and other_layer.exact
	return {"control":control,"packed":packed,"exact":exact,"cpu_initial":cpu_initial,"gpu_initial":initial,"cpu_updated":cpu_updated,"gpu_updated":gpu_updated,"other_layer":other_layer}

func _run() -> void:
	if running:
		return
	running = true
	button.disabled = true
	var report := {"engine":Engine.get_version_info(),"device":OS.get_model_name(),"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"cases":[]}
	for packed: bool in [true,false]:
		for control: bool in [false,true]:
			status.text = "Test %d/4..." % (report.cases.size()+1)
			var row := await _case(control,packed)
			report.cases.append(row)
			print("TF_RF_CASE ",JSON.stringify(row))
	var packed_ok: bool = report.cases[0].exact and report.cases[1].exact
	var direct_ok: bool = report.cases[2].exact and report.cases[3].exact
	report["packed_exact"] = packed_ok
	report["direct_exact"] = direct_ok
	var shader_cases: Array = []
	if direct_ok and report.renderer=="mobile":
		for control: bool in [false,true]:
			status.text = "Shader bit doğrulaması..."
			shader_cases.append(await _shader_case(control))
	var shader_ok: bool = shader_cases.size()==2 and shader_cases[0].exact and shader_cases[1].exact
	report["shader_cases"] = shader_cases
	report["shader_exact"] = shader_ok
	print("TF_RF_SHADER_RESULT ",JSON.stringify(shader_cases))
	var filename := "TF_RF_%d.json" % int(Time.get_unix_time_from_system())
	var path := "user://"+filename
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(report))
		file.close()
		var dest := ProjectSettings.globalize_path("res://reports")
		if DirAccess.make_dir_recursive_absolute(dest)==OK and DirAccess.copy_absolute(ProjectSettings.globalize_path(path),dest.path_join(filename))==OK:
			path = "reports/"+filename
	status.text = "Packed=%s Direct=%s Shader=%s\n%s" % [str(packed_ok),str(direct_ok),str(shader_ok),path]
	button.disabled = false
	running = false
	if "--tf-ci" in OS.get_cmdline_user_args():
		print("TF_RF_PROBE_DONE packed_exact=",packed_ok," direct_exact=",direct_ok)
		get_tree().quit(0 if packed_ok and file!=null else 1)

func _shader_case(control: bool) -> Dictionary:
	var direct:=Texture2DArray.new()
	var packed:=Texture2DArray.new()
	var d_images: Array[Image]=[]
	var p_images: Array[Image]=[]
	for layer in range(2):
		var bytes:=_bytes(control,0,layer)
		d_images.append(Image.create_from_data(16,16,false,Image.FORMAT_RF,bytes))
		p_images.append(Image.create_from_data(16,16,false,Image.FORMAT_RGBA8,bytes))
	if direct.create_from_images(d_images)!=OK or packed.create_from_images(p_images)!=OK:
		return {"control":control,"exact":false,"reason":"array create failed"}
	var vp:=SubViewport.new()
	vp.size=Vector2i(16,16)
	vp.disable_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var rect:=ColorRect.new()
	rect.size=Vector2(16,16)
	vp.add_child(rect)
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://rf_bit_compare.gdshader")
	mat.set_shader_parameter("direct_data",direct)
	mat.set_shader_parameter("packed_data",packed)
	rect.material=mat
	var counts: Array=[]
	for layer in range(2):
		mat.set_shader_parameter("layer",layer)
		counts.append(await _shader_count(vp))
	var update:=_bytes(control,1,1)
	direct.update_layer(Image.create_from_data(16,16,false,Image.FORMAT_RF,update),1)
	packed.update_layer(Image.create_from_data(16,16,false,Image.FORMAT_RGBA8,update),1)
	for layer in range(2):
		mat.set_shader_parameter("layer",layer)
		counts.append(await _shader_count(vp))
	mat.set_shader_parameter("negative_control",true)
	var neg:=await _shader_count(vp)
	vp.queue_free()
	var exact: bool = neg.red==1 and neg.green==255
	for count in counts:
		exact=exact and count.red==0 and count.green==256
	return {"control":control,"exact":exact,"cases":counts,"negative_control":neg}

func _shader_count(vp: SubViewport) -> Dictionary:
	for i in range(3):
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	var image:=vp.get_texture().get_image()
	var red:=0
	var green:=0
	if image!=null and image.get_size()==Vector2i(16,16):
		for y in range(16):
			for x in range(16):
				var c:=image.get_pixel(x,y)
				if c.r>0.9 and c.g<0.1:
					red+=1
				if c.g>0.9 and c.r<0.1:
					green+=1
	return {"red":red,"green":green}
