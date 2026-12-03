extends SceneTree
func _initialize() -> void: call_deferred("verify")
func frames(n: int) -> void:
	for i in range(n): await process_frame
func tris() -> int:
	return RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
func add_test_objects(s: Node3D) -> Node3D:
	var group:=Node3D.new()
	s.add_child(group)
	var wall:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(24,13,.6)
	wall.position=Vector3(280,18,69)
	wall.mesh=mesh
	wall.cast_shadow=0
	group.add_child(wall)
	var oc:=OccluderInstance3D.new()
	var box:=BoxOccluder3D.new()
	box.size=mesh.size-Vector3(.18,.18,.18)
	oc.occluder=box
	wall.add_child(oc)
	var sphere:=SphereMesh.new()
	sphere.radius=.55
	sphere.height=1.1
	sphere.radial_segments=24
	sphere.rings=10
	for x in range(10):
		for z in range(10):
			var m:=MeshInstance3D.new()
			m.mesh=sphere
			m.position=Vector3(274+x*1.25,17+(x%3)*.5,74+z*1.7)
			m.cast_shadow=0
			group.add_child(m)
	return group
func verify() -> void:
	await frames(8)
	var s:=current_scene
	var b: Node=s.view_budget
	var ok: bool=root.size==Vector2i(2134,955) and s.p_menu.is_visible_in_tree() and s.exact_applied and s.terrain.collision_mode==3 and b.has_valid_terrain_occluder() and not s.get_node("Sun").shadow_enabled and root.use_occlusion_culling
	print("P17_BOOT ",JSON.stringify({"pass":ok,"mode":s.terrain.collision_mode,"native":s.terrain.get_meta("stock_native_mode",0),"terrain_occluder":b.has_valid_terrain_occluder(),"sun_shadows":s.get_node("Sun").shadow_enabled}))
	s.native_active=true
	s.p_menu.hide()
	s.stick.hide()
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var fixture:=add_test_objects(s)
	fixture.hide()
	for i in [6,0,1,5,9]:
		if i==9:
			fixture.show()
			s._o_pose(0)
		else: s._o_pose(i)
		var rows:={}
		for enable in [false,true]:
			b.set_occlusion_enabled(enable)
			await frames(12)
			var gpu: Array[float]=[]
			var wall: Array[float]=[]
			var prev:=Time.get_ticks_usec()
			for j in range(8):
				await process_frame
				var now:=Time.get_ticks_usec()
				wall.append((now-prev)/1000.0)
				prev=now
				var ms:=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
				if ms>0.: gpu.append(ms)
			gpu.sort()
			wall.sort()
			rows[enable]={"vis":tris(),"gpu":gpu[4] if gpu.size()==8 else -1.,"wall":wall[4],"view":root.get_texture().get_image(),"enabled":root.use_occlusion_culling}
		var eq: bool=rows[false].view.get_data()==rows[true].view.get_data()
		ok=ok and eq and rows[true].vis<=rows[false].vis
		if i==9: ok=ok and rows[true].vis<rows[false].vis-20000 and rows[true].enabled
		if i==6: ok=ok and not rows[true].enabled
		if not eq:
			rows[false].view.save_png("/tmp/p17_%d_off.png"%i)
			rows[true].view.save_png("/tmp/p17_%d_on.png"%i)
		for key in rows: rows[key].erase("view")
		print("P17_AB ",JSON.stringify({"pose":i,"pixel_exact":eq,"off":rows[false],"on":rows[true]}))
	b.set_occlusion_enabled(false)
	s._o_pose(0)
	s.camera.rotate_y(PI)
	await frames(5)
	var away_with := tris()
	fixture.hide()
	await frames(5)
	var away_without := tris()
	ok=ok and away_with==away_without
	print("P17_FRUSTUM ",JSON.stringify({"objects_in_scene":away_with,"objects_hidden":away_without,"pass":away_with==away_without}))
	# Walkable surface must remain away from the render camera and at region seams.
	var bodies: Array[RigidBody3D]=[]
	var points: Array[Vector2]=[Vector2(40,220),Vector2(127.8,190),Vector2(128.2,190),Vector2(350,337)]
	var gaps: Array[float]=[]
	# A radius-10 camera far plane is intentionally too short to see any probe.
	s.camera.far=20
	for point in points:
		var h: float=s.terrain.data.get_height(Vector3(point.x,0,point.y))
		var body:=RigidBody3D.new()
		body.collision_layer=0
		body.collision_mask=s.terrain.collision_layer
		var shape:=CollisionShape3D.new()
		var ball:=SphereShape3D.new()
		ball.radius=.28
		shape.shape=ball
		body.add_child(shape)
		s.add_child(body)
		body.position=Vector3(point.x,h+3,point.y)
		bodies.append(body)
	for t in range(100): await physics_frame
	for body in bodies:
		var height: float=s.terrain.data.get_height(body.position)
		gaps.append(body.position.y-height)
		ok=ok and body.position.y-height>=.15 and body.position.y-height<.85 and not s.camera.is_position_in_frustum(body.position)
	b.mesh_chunk_samples=32
	b.mesh_lod_levels=5
	b.camera_far_m=96
	b.camera_fov=70
	var inspector: bool=b.apply_profile() and s.terrain.mesh_size==32 and s.terrain.mesh_lods==5 and s.camera.far==96 and s.camera.fov==70 and s.terrain.collision_mode==3
	s.terrain.data.height_maps_changed.emit()
	var invalidated: bool=not b.has_valid_terrain_occluder()
	ok=ok and inspector and invalidated
	print("P17_PHYSICS ",JSON.stringify({"body_gaps_m":gaps,"full_mode":s.terrain.collision_mode,"inspector":inspector,"invalidate_on_edit":invalidated}))
	print("P17_PASS ",ok)
	quit(0 if ok else 2)
