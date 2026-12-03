extends SceneTree
func _initialize() -> void: call_deferred("verify")
func frames(n: int) -> void:
	for i in range(n): await process_frame
func verify() -> void:
	await frames(8)
	var s:=current_scene
	s.native_active=true
	var b: Node=s.view_budget
	var rays: int=ProjectSettings.get_setting("rendering/occlusion_culling/occlusion_rays_per_thread")
	var had: bool=s.p_menu.is_visible_in_tree() and not root.use_occlusion_culling and not b.occlusion_requested and not b.has_valid_terrain_occluder() and rays==32 and s.camera.far==160 and s.camera.fov==75 and s.bounds_enabled and s.exact_applied and s.terrain.mesh_size==48 and s.terrain.mesh_lods==4 and not s.get_node("Sun").shadow_enabled and s.terrain.collision_mode==3
	b.only_inside_occlusion_zones=true
	b.occlusion_zones.assign([AABB(Vector3(278,-10,53),Vector3(4,50,4))])
	b.set_occlusion_enabled(true)
	s._o_pose(0)
	await frames(5)
	var inside: bool=root.use_occlusion_culling and b.has_valid_terrain_occluder()
	s._o_pose(5)
	await frames(4)
	s.camera.position.z-=10
	await frames(5)
	var outside:=not root.use_occlusion_culling
	s._o_pose(0)
	await frames(5)
	var reentry:=root.use_occlusion_culling
	s.camera.position.y+=35
	await frames(5)
	var aerial:=not root.use_occlusion_culling
	s._o_pose(0)
	await frames(5)
	var still:=root.use_occlusion_culling
	b.set_occlusion_enabled(false)
	var manual:=not root.use_occlusion_culling
	b.set_occlusion_enabled(true)
	s.terrain.data.control_maps_changed.emit()
	await frames(3)
	var invalidated: bool=not b.has_valid_terrain_occluder()
	var ok:=had and inside and outside and reentry and aerial and still and manual and invalidated
	print("P18_BOOT ",JSON.stringify({"pass":ok,"launch":had,"rays":rays,"inside":inside,"outside":outside,"reentry":reentry,"aerial_fallback":aerial,"manual_off":manual,"terrain_edit_fallback":invalidated,"npc_physics_mode":s.terrain.collision_mode}))
	quit(0 if ok else 2)
