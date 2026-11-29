extends SceneTree
func fail(message: String) -> void:
	push_error("TF_ASTC_GPU_FAIL "+message)
	quit(1)
func _initialize() -> void:
	if RenderingServer.get_current_rendering_method()!="mobile" or RenderingServer.get_current_rendering_driver_name()!="vulkan":
		fail("renderer")
		return
	var rd:=RenderingServer.get_rendering_device()
	if rd==null:
		fail("device")
		return
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		fail("args")
		return
	print("TF_ASTC_GPU_SUPPORT astc=",rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ASTC_4x4_UNORM_BLOCK,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT)," etc2=",rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_ETC2_R8G8B8A8_UNORM_BLOCK,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT))
	for kind: String in ["albedo_height","normal_roughness"]:
		for codec: String in ["astc4","etc2"]:
			var images: Array[Image]=[]
			for id: String in ["forrest_ground_01","forrest_ground_03"]:
				var path:=args[0].path_join(id+"__"+kind+"__"+codec+".res")
				var im:=ResourceLoader.load(path,"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
				if im==null or im.get_size()!=Vector2i(1024,1024) or im.get_mipmap_count()!=10 or not im.is_compressed() or im.get_data_size()!=1398128:
					fail("source "+path)
					return
				images.append(im)
			var arr:=Texture2DArray.new()
			var t:=Time.get_ticks_usec()
			var err:=arr.create_from_images(images)
			var elapsed:=Time.get_ticks_usec()-t
			if err!=OK:
				print("TF_ASTC_GPU_REJECT ",kind," ",codec," create_error=",err)
				continue
			if arr.get_layers()!=2 or arr.get_width()!=1024 or arr.get_height()!=1024 or not arr.has_mipmaps():
				fail("array shape")
				return
			var exact:=true
			for i in range(2):
				var got:=arr.get_layer_data(i)
				if got==null or got.get_format()!=images[i].get_format() or got.get_data()!=images[i].get_data():
					exact=false
			print("TF_ASTC_GPU_RESULT ",kind," ",codec," exact=",exact," source_bytes=",images[0].get_data_size()," upload_call_us=",elapsed," array_format=",arr.get_format())
	quit(0)
