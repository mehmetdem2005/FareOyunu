extends SceneTree
func _initialize():call_deferred("run")
func sample()->int:
	for i in range(24):await process_frame
	await RenderingServer.frame_post_draw
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
func run():
	assert(RenderingServer.get_current_rendering_method()=="mobile")
	root.size=Vector2i(640,360)
	var n:=Node3D.new();root.add_child(n)
	var cam:=Camera3D.new();n.add_child(cam);cam.position=Vector3(0,0,20);cam.look_at(Vector3.ZERO);cam.make_current()
	var wall:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(20,20,1);wall.mesh=box;n.add_child(wall)
	var occ:=OccluderInstance3D.new();var proxy:=ArrayOccluder3D.new()
	proxy.set_arrays(PackedVector3Array([Vector3(-9,-9,0),Vector3(9,-9,0),Vector3(-9,9,0),Vector3(9,9,0)]),PackedInt32Array([0,1,2,1,3,2,0,2,1,1,2,3]));occ.occluder=proxy;n.add_child(occ)
	var cube:=BoxMesh.new()
	for i in range(48):
		var inst:=MeshInstance3D.new();inst.mesh=cube;n.add_child(inst);inst.position=Vector3((i%8-3.5)*.9,(i/8-2.5)*.9,-6)
	root.use_occlusion_culling=false
	var before:int=await sample()
	root.use_occlusion_culling=true
	var after:int=await sample()
	root.use_occlusion_culling=false
	var restored:int=await sample()
	print("NATIVE_OCCLUSION_COUNTS ",before," ",after," ",restored)
	assert(before>=49 and after<before and restored==before)
	print("NATIVE_OCCLUSION_PASS")
	quit()
