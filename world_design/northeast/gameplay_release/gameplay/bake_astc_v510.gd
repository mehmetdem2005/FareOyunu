extends SceneTree
const SRC="res://northeast/paint/runtime/"
const DST="res://northeast/paint/runtime_astc/"
func _initialize():call_deferred("run")
func run():
	var args:=OS.get_cmdline_user_args();var shard:int=int(args[0]) if args.size()>0 else 0;var total:int=int(args[1]) if args.size()>1 else 1
	DirAccess.make_dir_recursive_absolute(DST)
	var names:=DirAccess.get_files_at(SRC);names.sort()
	var i:int=0
	for name:String in names:
		if not name.ends_with(".res"):continue
		var selected:bool=i%total==shard;i+=1
		if not selected:continue
		var source:ImageTexture=load(SRC+name);var im:Image=source.get_image()
		var before:int=im.get_data_size();assert(im.get_format()==Image.FORMAT_RGBA8 and im.has_mipmaps())
		var result:int=im.compress(Image.COMPRESS_ASTC,Image.COMPRESS_SOURCE_GENERIC,Image.COMPRESS_PROFILE_MAX_QUALITY)
		assert(result==OK and im.get_format()==Image.FORMAT_ASTC_4x4 and im.has_mipmaps())
		var tex:=ImageTexture.create_from_image(im);assert(ResourceSaver.save(tex,DST+name,ResourceSaver.FLAG_COMPRESS)==OK)
		print("ASTC_BAKE ",name," ",before," ",im.get_data_size())
	print("ASTC_SHARD_PASS ",shard);quit()
