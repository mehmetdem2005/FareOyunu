extends SceneTree
const A=preload("res://addons/terrain_3d/src/mobile_auto_profile.gd")
const Setup=preload("res://addons/terrain_3d/src/mobile_size_setup.gd")

func _initialize() -> void:
	call_deferred("_check")
func _native_mode(t: Terrain3D, camera: Camera3D) -> int:
	for i in 12:
		camera.position.x+=.5
		await process_frame
	var stats: Dictionary=t.get_meta("stock_native_stats",{})
	return int(stats.get("mode",-1))

func _check() -> void:
	var t:=Terrain3D.new()
	t.material=Terrain3DMaterial.new()
	t.material.world_background=Terrain3DMaterial.NONE
	root.add_child(t)
	var first:=A.configure_new(t,false)
	var directory:="res://terrain_data/auto_profile_ci"
	var generated:=Setup.create_grid(t,64,.25,2,1,directory)
	var packed:=PackedScene.new()
	var can_pack:=packed.pack(t)==OK
	var copy:=packed.instantiate() as Terrain3D if can_pack else null
	var camera:=Camera3D.new()
	camera.position=Vector3(3,8,9)
	root.add_child(camera)
	camera.current=true
	camera.look_at(Vector3.ZERO,Vector3.UP)
	t.set_camera(camera)
	var runtime_finite:=await _native_mode(t,camera)
	t.material.world_background=Terrain3DMaterial.FLAT
	var runtime_flat:=await _native_mode(t,camera)
	t.material.world_background=Terrain3DMaterial.NONE
	var runtime_return:=await _native_mode(t,camera)
	var populated:=Setup.create_grid(t,64,.25,1,1,"res://terrain_data/should_not_exist")
	var cases: Array[bool]=[
		first.apply and first.mode==1,
		generated.get("ok",false),
		generated.get("auto_mobile",{}).get("mode",0)==3,
		copy!=null and copy.get_meta(A.MODE_KEY,0)==3 and copy.data_directory==directory,
		not populated.get("ok",true) and t.get_meta(A.MODE_KEY,0)==3,
		A.propose("mobile",true,true,0,0,null).reason=="explicit_mode",
		A.propose("mobile",true,true,0,0,1).reason=="explicit_mode",
		A.propose("mobile",true,false,0,null,null).mode==1,
		A.propose("mobile",true,true,1,null,null).mode==1,
		not A.propose("gl_compatibility",true,true,0,null,null).apply,
		not t.has_meta("stock_static_bounds_verified"),
		runtime_finite==3,
		runtime_flat==1,
		runtime_return==3,
	]
	if is_instance_valid(copy):
		copy.free()
	for i in cases.size():
		if not cases[i]:
			push_error("TERRAIN_AUTO_FAIL case="+str(i)+" "+str(generated)+" runtime="+str([runtime_finite,runtime_flat,runtime_return]))
			quit(1)
			return
	print("TERRAIN_AUTO_READY ",cases.size())
	quit()
