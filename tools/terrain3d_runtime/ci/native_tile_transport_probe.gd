extends SceneTree
# Exact native GeneratedTexture test. Scratch maps only, no live terrain.
var failed := false
func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed=true
		push_error("TF_NATIVE_TILE_FAIL: "+message)

func _run() -> void:
	var cases := [
		[Vector2i(100,100),Vector2i(101,101)],
		[Vector2i(255,255),Vector2i(256,255),Vector2i(255,256),Vector2i(256,256)],
		[Vector2i(511,100),Vector2i(512,100)],
		[Vector2i(511,511),Vector2i(512,511),Vector2i(511,512),Vector2i(512,512)]
	]
	for case_id in range(cases.size()):
		var initial: Array[Image]=[]
		var updated: Array[Image]=[]
		var masks := PackedInt32Array([0,0,0,0])
		for region in range(4):
			var img := Image.create_empty(512,512,false,Image.FORMAT_RF)
			img.fill(Color(-3.125+float(region)*0.375,0,0,1))
			initial.append(img)
			updated.append(img.duplicate() as Image)
		for pt: Vector2i in cases[case_id]:
			var region := floori(float(pt.y)/512.0)*2+floori(float(pt.x)/512.0)
			var local := Vector2i(posmod(pt.x,512),posmod(pt.y,512))
			var slot := floori(float(local.y)/256.0)*2+floori(float(local.x)/256.0)
			updated[region].set_pixelv(local,Color(-17.125+float(case_id)*0.03125,0,0,1))
			masks[region]|=1<<slot
		var old_times: Array[int]=[]
		var new_times: Array[int]=[]
		var old_bytes := 0
		var new_bytes := 0
		for repetition in range(3):
			for tiled in ([false,true] if repetition%2==0 else [true,false]):
				var result: Dictionary=ClassDB.class_call_static("Terrain3DData","tf_probe_tile_transport",initial,updated,masks,tiled)
				_check(str(result.get("error","invalid")).is_empty() and bool(result.get("tiled",false))==tiled,"native parity case %d"%case_id)
				if failed:
					quit(1)
					return
				if tiled:
					new_times.append(int(result["submit_us"]))
					new_bytes=int(result["bytes"])
					_check(int(result["layers"])==[1,4,2,4][case_id],"tiled count")
				else:
					old_times.append(int(result["submit_us"]))
					old_bytes=int(result["bytes"])
					_check(int(result["layers"])==[1,1,2,4][case_id],"legacy count")
		old_times.sort()
		new_times.sort()
		_check(old_bytes==[1048576,1048576,2097152,4194304][case_id] and new_bytes==[262144,1048576,524288,1048576][case_id],"payload")
		print("TF_NATIVE_TILE_OK case=",case_id," old_bytes=",old_bytes," new_bytes=",new_bytes," old_us=",old_times[1]," new_us=",new_times[1])
	# All-four case: alternate the existing tile extraction against direct
	# row staging on identical RF data, exact GPU readback in both paths.
	var bulk_initial: Array[Image]=[]
	var bulk_updated: Array[Image]=[]
	for region in range(2):
		var src:=Image.create_empty(512,512,false,Image.FORMAT_RF)
		src.fill(Color(-3.125+float(region),0,0,1))
		var dst:=src.duplicate() as Image
		for y in range(512):
			for x in range(512):
				dst.set_pixel(x,y,Color(float(x-y)*0.03125+float(region),0,0,1))
		bulk_initial.append(src)
		bulk_updated.append(dst)
	for n in [1,2]:
		var bulk_masks:=PackedInt32Array([15,15 if n==2 else 0])
		var bulk_targets: Array[Image]=[bulk_updated[0],bulk_updated[1] if n==2 else bulk_initial[1]]
		var base_times: Array[int]=[]
		var bulk_times: Array[int]=[]
		for rep in range(5):
			for bulk in ([false,true] if rep%2==0 else [true,false]):
				var v: Dictionary=ClassDB.class_call_static("Terrain3DData","tf_probe_tile_transport",bulk_initial,bulk_targets,bulk_masks,true,bulk)
				_check(str(v.get("error","invalid")).is_empty() and bool(v.get("tiled",false)) and int(v.get("layers",0))==n*4 and int(v.get("bytes",0))==n*1048576,"bulk full tile parity")
				if failed:
					quit(1)
					return
				if bulk:
					bulk_times.append(int(v["submit_us"]))
				else:
					base_times.append(int(v["submit_us"]))
		base_times.sort()
		bulk_times.sort()
		print("TF_NATIVE_TILE_BULK_OK regions=",n," original_us=",base_times[2]," bulk_us=",bulk_times[2]," bytes=",n*1048576)
	# Requesting tiling on a 256-size RF region must retain the full-layer path.
	var small := Image.create_empty(256,256,false,Image.FORMAT_RF)
	var changed := small.duplicate() as Image
	changed.set_pixel(1,1,Color(4.125,0,0,1))
	var small_initial: Array[Image]=[small]
	var small_updated: Array[Image]=[changed]
	var fallback: Dictionary=ClassDB.class_call_static("Terrain3DData","tf_probe_tile_transport",small_initial,small_updated,PackedInt32Array([1]),true)
	_check(str(fallback.get("error","invalid")).is_empty() and not bool(fallback.get("tiled",true)) and int(fallback.get("bytes",0))==262144,"non-512 fallback")
	if not failed:
		print("TF_NATIVE_TILE_FALLBACK_OK")
	quit(1 if failed else 0)
