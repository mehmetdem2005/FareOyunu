extends SceneTree
const TEX=preload("res://gameplay/runtime_textures.gd")
func _initialize():call_deferred("run")
func run():
	var raw_bytes:int=0;var compressed_bytes:int=0;var max_rmse:float=0.0;var max_alpha:float=0.0;var count:int=0
	for name:String in DirAccess.get_files_at(TEX.RAW_ROOT):
		if not name.ends_with(".res"):continue
		var a:Image=load(TEX.RAW_ROOT+name).get_image();var b:Image=load(TEX.ASTC_ROOT+name).get_image()
		assert(a.get_format()==Image.FORMAT_RGBA8 and b.get_format()==Image.FORMAT_ASTC_4x4)
		assert(a.get_size()==b.get_size() and a.get_mipmap_count()==b.get_mipmap_count() and a.get_size()==Vector2i(1024,1024))
		raw_bytes+=a.get_data_size();compressed_bytes+=b.get_data_size();assert(b.decompress()==OK)
		var se:float=0.0;var ae:float=0.0;var n:int=0
		for y in range(3,1024,17):
			for x in range(5,1024,17):
				var c:Color=a.get_pixel(x,y);var d:Color=b.get_pixel(x,y)
				se+=pow(c.r-d.r,2)+pow(c.g-d.g,2)+pow(c.b-d.b,2);ae+=absf(c.a-d.a);n+=1
		var rmse:float=sqrt(se/(n*3.0));var alpha:float=ae/n
		max_rmse=maxf(max_rmse,rmse);max_alpha=maxf(max_alpha,alpha);count+=1
		print("ASTC_QUALITY ",name," rgb_rmse=",rmse," alpha_mae=",alpha)
	assert(count==56 and compressed_bytes<raw_bytes*.251)
	# Both resource sets preserve all IDs and numeric material parameters, including AO and UV scales.
	var a:Terrain3DAssets=load("res://northeast/paint/assets_runtime.tres");var b:Terrain3DAssets=load("res://northeast/paint/assets_runtime_astc.tres")
	assert(a.get_texture_count()==28 and b.get_texture_count()==28)
	for i in range(28):
		var x=a.get_texture_asset(i);var y=b.get_texture_asset(i)
		for prop in ["id","name","normal_depth","ao_strength","uv_scale","detiling_rotation","detiling_shift"]:assert(x.get(prop)==y.get(prop))
	print("ASTC_ASSETS_PASS count=",count," raw_bytes=",raw_bytes," compressed_bytes=",compressed_bytes," max_rgb_rmse=",max_rmse," max_alpha_mae=",max_alpha)
	quit()
