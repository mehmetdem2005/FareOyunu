extends SceneTree
const Main = preload("res://pbr_integrated_walk.tscn")
var s: Node3D
func _initialize() -> void:
	call_deferred("run")
func frames(n: int) -> void:
	for i in range(n): await process_frame
func capture() -> PackedByteArray:
	var img := root.get_texture().get_image()
	return img.get_data() if img != null else PackedByteArray()
func time_sample() -> Dictionary:
	var wall: Array[float] = []
	var render: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in range(10):
		await process_frame
		var now := Time.get_ticks_usec()
		wall.append(float(now-last)*0.001)
		last = now
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if gpu > 0.0 and is_finite(gpu): render.append(gpu)
	wall.sort()
	render.sort()
	return {"wall_p50":wall[5],"gpu_p50":render[render.size()>>1] if not render.is_empty() else 0.0,"gpu_reads":render.size()}
func run() -> void:
	s = Main.instantiate()
	root.add_child(s)
	await frames(6)
	if not s.k4_verified or not s.p8_baked_active:
		push_error("P9: base guards inactive")
		quit(2)
		return
	s.native_active = true
	s.p_menu.hide()
	s.stick.hide()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	s._p_apply("k4")
	s._set_bounds(true)
	# Specialization only for the known no-fog, shadowless sun fixture.
	var shader := Shader.new()
	var base: String = s.ProbeK4Static.code
	var previous := "return vec3(texelFetch(_height_maps,p,0).r,\n\t\t\ttexelFetch(_height_maps,p+ivec3(1,0,0),0).r,\n\t\t\ttexelFetch(_height_maps,p+ivec3(0,1,0),0).r);"
	var gather := "vec4 gathered = textureGather(_height_maps,vec3((vec2(p.xy)+1.0)/vec2(dims.xy),float(p.z)),0);\n\t\treturn gathered.wzx;"
	shader.code = base.replace(previous,gather)
	if shader.code == base:
		quit(2)
		return
	for pose in [0,1,5,6]:
		s._o_pose(pose)
		var ref := PackedByteArray()
		for id in [0,1,1,0]:
			s.exact_probe = shader if id == 1 else null
			s._apply_material()
			await frames(9)
			var px := capture()
			if ref.is_empty(): ref = px
			var result := await time_sample()
			result.merge({"pose":pose,"specialized":id==1,"pixels_equal":px==ref and not px.is_empty(),
				"viewport":[root.size.x,root.size.y]})
			print("P9_GATHER ",JSON.stringify(result))
	print("P9_GATHER_READY")
	quit()
