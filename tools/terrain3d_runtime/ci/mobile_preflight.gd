extends SceneTree
func _initialize() -> void:
	var method:=RenderingServer.get_current_rendering_method()
	var driver:=RenderingServer.get_current_rendering_driver_name()
	print("TF_RENDERER method=",method," driver=",driver)
	if method!="mobile" or driver!="vulkan" or RenderingServer.get_rendering_device()==null:
		push_error("TF_MOBILE_PREFLIGHT_FAIL")
		quit(1)
		return
	print("TF_MOBILE_PREFLIGHT_OK method=mobile driver=vulkan")
	quit(0)
