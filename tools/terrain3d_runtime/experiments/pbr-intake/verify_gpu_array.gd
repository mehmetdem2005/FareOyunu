extends SceneTree

func fail(message: String) -> void:
	push_error("TF_GPU_ARRAY_FAIL "+message)
	quit(1)

func _initialize() -> void:
	if RenderingServer.get_current_rendering_method()!="mobile" or RenderingServer.get_current_rendering_driver_name()!="vulkan" or RenderingServer.get_rendering_device()==null:
		fail("not actual Mobile Vulkan")
		return
	print("TF_GPU_RENDERER_OK method=mobile driver=vulkan")
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:
		fail("args")
		return
	var root:=args[0]
	var images_a: Array[Image]=[]
	var images_n: Array[Image]=[]
	for id: String in ["forrest_ground_01","forrest_ground_03"]:
		for kind: String in ["albedo_height","normal_roughness"]:
			var img:=ResourceLoader.load(root.path_join(id).path_join("mips").path_join(kind+"_mips.res"),"Image",ResourceLoader.CACHE_MODE_IGNORE) as Image
			if img==null or img.get_format()!=Image.FORMAT_RGBA8 or img.get_size()!=Vector2i(1024,1024) or img.get_mipmap_count()!=10:
				fail("source "+id+" "+kind)
				return
			if kind=="albedo_height":
				images_a.append(img)
			else:
				images_n.append(img)
	for imgs: Array in [images_a,images_n]:
		var typed: Array[Image]=[]
		typed.assign(imgs)
		var arr:=Texture2DArray.new()
		var t:=Time.get_ticks_usec()
		if arr.create_from_images(typed)!=OK:
			fail("create")
			return
		var elapsed:=Time.get_ticks_usec()-t
		if arr.get_layers()!=2 or arr.get_width()!=1024 or arr.get_height()!=1024 or not arr.has_mipmaps():
			fail("array shape")
			return
		for i in range(2):
			var retrieved:=arr.get_layer_data(i)
			if retrieved==null:
				fail("GPU layer readback null")
				return
			var expected:=typed[i]
			var got:=retrieved.get_data()
			var wanted:=expected.get_data()
			print("TF_GPU_READBACK_INFO renderer=",RenderingServer.get_current_rendering_method()," format=",retrieved.get_format()," levels=",retrieved.get_mipmap_count()+1," bytes=",got.size()," expected_bytes=",wanted.size())
			# Report each level separately, never silently accept a changed mip chain.
			var exact_levels:=0
			for level in range(mini(retrieved.get_mipmap_count(),expected.get_mipmap_count())+1):
				var a:=retrieved.get_mipmap_offset(level)
				var b:=expected.get_mipmap_offset(level)
				var size:=maxi(1,1024>>level)*maxi(1,1024>>level)*4
				var same:=got.slice(a,a+size)==wanted.slice(b,b+size)
				if same:
					exact_levels+=1
				print("TF_GPU_LEVEL level=",level," bytes=",size," exact=",same)
			if got!=wanted or retrieved.get_format()!=Image.FORMAT_RGBA8:
				fail("GPU layer readback mismatch; exact levels "+str(exact_levels))
				return
		print("TF_GPU_ARRAY_OK layers=2 levels=11 upload_call_us=",elapsed," readback_exact=true")
		# ETC2 trial: separate copies; never replace verified raw chain.
		var compressed: Array[Image]=[]
		var available:=true
		for original: Image in typed:
			var copy:=original.duplicate() as Image
			var err:=copy.compress(Image.COMPRESS_ETC2,Image.COMPRESS_SOURCE_GENERIC)
			if err!=OK or not copy.is_compressed() or copy.get_mipmap_count()!=10:
				available=false
				print("TF_ETC2_UNAVAILABLE error=",err)
				break
			compressed.append(copy)
		if available:
			var candidate:=Texture2DArray.new()
			var e:=candidate.create_from_images(compressed)
			if e==OK and candidate.get_layers()==2 and candidate.has_mipmaps():
				print("TF_ETC2_ARRAY_OK format=",compressed[0].get_format()," raw_bytes=",typed[0].get_data().size()," compressed_bytes=",compressed[0].get_data().size())
			else:
				print("TF_ETC2_UNAVAILABLE array_error=",e)
	quit(0)
