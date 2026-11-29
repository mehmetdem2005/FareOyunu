extends SceneTree
func _initialize() -> void:
	call_deferred("probe")
func probe() -> void:
	if RenderingServer.get_current_rendering_method()!="mobile" or RenderingServer.get_current_rendering_driver_name()!="vulkan":
		push_error("TF_RENDER_BUFFER_PROBE_FAIL renderer")
		quit(1)
		return
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3:
		quit(1)
		return
	var mode:=args[0]
	var side:=int(args[1])
	var scale:=float(args[2])
	var vp:=SubViewport.new()
	vp.size=Vector2i(side,side)
	vp.scaling_3d_scale=scale
	vp.own_world_3d=true
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var e:=Environment.new()
	e.background_mode=Environment.BG_COLOR
	e.background_color=Color(0.2,0.2,0.2)
	e.glow_enabled=mode=="glow"
	var env:=WorldEnvironment.new()
	env.environment=e
	vp.add_child(env)
	var cam:=Camera3D.new()
	cam.position=Vector3(0,0,3)
	if mode=="dof":
		var attrs:=CameraAttributesPractical.new()
		attrs.dof_blur_far_enabled=true
		attrs.dof_blur_far_distance=1.0
		attrs.dof_blur_amount=0.2
		cam.attributes=attrs
	vp.add_child(cam)
	cam.current=true
	var mesh:=MeshInstance3D.new()
	mesh.mesh=BoxMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(0.8,0.4,0.2)
	mesh.material_override=mat
	vp.add_child(mesh)
	print("TF_RENDER_BUFFER_CASE mode=",mode," size=",side," scale=",scale)
	for frame in range(5):
		await RenderingServer.frame_post_draw
	var image:=vp.get_texture().get_image()
	print("TF_RENDER_BUFFER_DONE size=",image.get_size() if image!=null else Vector2i.ZERO)
	quit(0)
