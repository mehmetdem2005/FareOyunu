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
