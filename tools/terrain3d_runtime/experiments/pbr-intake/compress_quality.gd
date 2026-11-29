extends SceneTree

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:
		quit(1)
		return
	var input:=args[0]
	var output:=args[1]
	var modes: Array[Dictionary]=[
		{"name":"etc2","mode":Image.COMPRESS_ETC2,"profile":Image.COMPRESS_PROFILE_MAX_QUALITY,"format":Image.FORMAT_ETC2_RGBA8},
		{"name":"astc4","mode":Image.COMPRESS_ASTC,"profile":Image.COMPRESS_PROFILE_MAX_QUALITY,"format":Image.FORMAT_ASTC_4x4},
		{"name":"astc6","mode":Image.COMPRESS_ASTC,"profile":Image.COMPRESS_PROFILE_COMPRESSED,"format":Image.FORMAT_ASTC_6x6}
	]
	for id: String in ["forrest_ground_01","forrest_ground_03"]:
		for kind: String in ["albedo_height","normal_roughness"]:
			var raw:=FileAccess.get_file_as_bytes(input.path_join(id).path_join("mips").path_join(kind+".rgba8"))
			if raw.size()!=5592404:
				push_error("TF_COMPRESS_FAIL source")
				quit(1)
				return
			var original:=Image.create_from_data(1024,1024,true,Image.FORMAT_RGBA8,raw)
			for spec: Dictionary in modes:
				var candidate:=original.duplicate() as Image
				var start:=Time.get_ticks_usec()
				# Explicit RGBA: do not discard normal blue or scalar alpha.
				var err:=candidate.compress_from_channels(spec.mode,Image.USED_CHANNELS_RGBA,spec.profile)
				var elapsed:=Time.get_ticks_usec()-start
				if err!=OK or candidate.get_format()!=spec.format or candidate.get_mipmap_count()!=10:
					push_error("TF_COMPRESS_FAIL "+str(spec.name)+" error="+str(err)+" format="+str(candidate.get_format()))
					quit(1)
					return
				var bytes:=candidate.get_data().size()
				var name:=id+"__"+kind+"__"+str(spec.name)
				var save_error:=ResourceSaver.save(candidate,output.path_join(name+".res"),ResourceSaver.FLAG_COMPRESS)
				if save_error!=OK or candidate.decompress()!=OK or candidate.get_mipmap_count()!=10:
					push_error("TF_COMPRESS_FAIL decode "+name)
					quit(1)
					return
				if candidate.get_format()!=Image.FORMAT_RGBA8:
					candidate.convert(Image.FORMAT_RGBA8)
				var decoded:=candidate.get_data()
				if decoded.size()!=raw.size() or candidate.get_size()!=Vector2i(1024,1024):
					print("TF_COMPRESS_REJECT ",name," compressed_bytes=",bytes," decoded_bytes=",decoded.size()," expected=",raw.size()," size=",candidate.get_size()," format=",candidate.get_format()," levels=",candidate.get_mipmap_count()+1)
					for level in range(candidate.get_mipmap_count()+1):
						print("TF_COMPRESS_OFFSET ",name," level=",level," offset=",candidate.get_mipmap_offset(level))
					# Keep rejected compressed candidate for diagnosis, not runtime.
					continue
				var f:=FileAccess.open(output.path_join(name+".rgba8"),FileAccess.WRITE)
				if f==null:
					quit(1)
					return
				f.store_buffer(decoded)
				f.close()
				print("TF_COMPRESS_OK ",name," bytes=",bytes," encode_us=",elapsed)
	quit(0)
