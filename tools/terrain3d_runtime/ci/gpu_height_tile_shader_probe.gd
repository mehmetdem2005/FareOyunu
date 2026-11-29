extends SceneTree
# Actual Compatibility fragment shader comparison using the exact shared
# coordinate helper embedded in both terrain shaders. No terrain mutation.
const R := 512
const T := 256
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed=true
		push_error("TF_TILE_SHADER_FAIL: "+message)

func _extract(path: String) -> String:
	var src := FileAccess.get_file_as_string(path)
	var begin := src.find("// TF_HEIGHT_TILE_ADDRESS_BEGIN")
	var end := src.find("// TF_HEIGHT_TILE_ADDRESS_END")
	if begin<0 or end<=begin:
		return ""
	return src.substr(begin,end-begin)

func _pack(img: Image) -> Image:
	return Image.create_from_data(img.get_width(),img.get_height(),false,Image.FORMAT_RGBA8,img.get_data())

func _run() -> void:
	var helper := _extract("res://shaders/world_surface.gdshader")
	var other := _extract("res://shaders/terrain3d_lightweight.gdshader")
	if helper.is_empty() or helper!=other:
		_check(false,"terrain helper mismatch")
		quit(1)
		return
	var full_images: Array[Image]=[]
	var tile_images: Array[Image]=[]
	var coords: Array[Vector3i]=[]
	var expected: Array[int]=[]
	var probe_regions := [0,1,31,63]
	# Exercise last possible tile layer (255), seam coordinates and signs.
	var xy := [Vector2i(0,0),Vector2i(255,255),Vector2i(256,255),Vector2i(255,256),Vector2i(256,256),Vector2i(511,511),Vector2i(511,0),Vector2i(0,511),Vector2i(17,290)]
	var blank := Image.create_empty(R,R,false,Image.FORMAT_RGBA8)
	var tile_blank := Image.create_empty(T,T,false,Image.FORMAT_RGBA8)
	for region in range(64):
		if region not in probe_regions:
			full_images.append(blank)
			for slot in range(4):
				tile_images.append(tile_blank)
			continue
		var rf := Image.create_empty(R,R,false,Image.FORMAT_RF)
		for i in range(xy.size()):
			var pt: Vector2i=xy[i]
			# Nontrivial mantissa and negative values, exact expected bits
			# derived from authoritative RF bytes, not color conversion.
			var value := float(region+1)*0.01234567+float(i+1)*0.0314159
			if i%2==0:
				value=-value
			rf.set_pixelv(pt,Color(value,0,0,1))
		var bytes := rf.get_data()
		for pt: Vector2i in xy:
			coords.append(Vector3i(pt.x,pt.y,region))
			expected.append(bytes.decode_u32((pt.y*R+pt.x)*4))
		full_images.append(_pack(rf))
		for slot in range(4):
			tile_images.append(_pack(rf.get_region(Rect2i(Vector2i(slot%2,floori(float(slot)/2.0))*T,Vector2i(T,T)))))
	var full := Texture2DArray.new()
	var tiled := Texture2DArray.new()
	if full.create_from_images(full_images)!=OK or tiled.create_from_images(tile_images)!=OK:
		_check(false,"texture creation")
		quit(1)
		return
	# Add 4 missing/out-of-range/legacy mapping checks in the shader itself.
	var code := "shader_type canvas_item;\nrender_mode unshaded;\nuniform highp sampler2DArray full_tex : filter_nearest, repeat_disable;\nuniform highp sampler2DArray tiled_tex : filter_nearest, repeat_disable;\n"+helper+"\nuint word(vec4 c){uvec4 b=uvec4(round(clamp(c,vec4(0.0),vec4(1.0))*255.0));return b.r|(b.g<<8u)|(b.b<<16u)|(b.a<<24u);}\nvoid fragment(){int i=int(floor(UV.x*"+str(coords.size()+4)+".0)); ivec3 c=ivec3(0); uint wanted=0u; bool ok=false;\n"
	for i in range(coords.size()):
		var c: Vector3i=coords[i]
		code+="if(i==%d){c=ivec3(%d,%d,%d);wanted=%du;}\n"%[i,c.x,c.y,c.z,expected[i]]
	code+="if(i<%d){ok=word(texelFetch(full_tex,tf_height_coord(c,512,false),0))==wanted && word(texelFetch(tiled_tex,tf_height_coord(c,512,true),0))==wanted;}\n"%coords.size()
	code+="if(i==%d){ok=all(equal(tf_height_coord(ivec3(511,511,-1),512,true),ivec3(511,511,-1)));}\n"%coords.size()
	code+="if(i==%d){ok=all(equal(tf_height_coord(ivec3(512,0,1),512,true),ivec3(512,0,1)));}\n"%(coords.size()+1)
	code+="if(i==%d){ok=all(equal(tf_height_coord(ivec3(100,100,2),256,true),ivec3(100,100,2)));}\n"%(coords.size()+2)
	code+="if(i==%d){ok=all(equal(tf_height_coord(ivec3(511,511,63),512,true),ivec3(255,255,255)));}\n"%(coords.size()+3)
	code+="COLOR=ok?vec4(1.0,1.0,1.0,1.0):vec4(1.0,0.0,0.0,1.0);}"
	var shader := Shader.new()
	shader.code=code
	var mat := ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("full_tex",full)
	mat.set_shader_parameter("tiled_tex",tiled)
	var vp := SubViewport.new()
	vp.size=Vector2i(coords.size()+4,4)
	vp.disable_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var rect := ColorRect.new()
	rect.size=Vector2(vp.size)
	rect.material=mat
	vp.add_child(rect)
	for frame in range(3):
		await process_frame
		await RenderingServer.frame_post_draw
	var result := vp.get_texture().get_image()
	_check(result!=null and result.get_size()==vp.size,"shader readback size")
	if result!=null:
		for i in range(coords.size()+4):
			var pixel := result.get_pixel(i,2)
			_check(pixel.g>0.9 and pixel.b>0.9,"shader bit comparison %d"%i)
	vp.queue_free()
	if not failed:
		print("TF_TILE_SHADER_OK samples=",coords.size()," guards=4 last_layer=255 exact=true")
	quit(1 if failed else 0)
