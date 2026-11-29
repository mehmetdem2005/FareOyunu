extends SceneTree
# Isolated Compatibility renderer proof. Not used by the terrain shader.
const REGION := 512
const TILE := 256
const LAYERS := 256
var _failed := false

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed=true
		push_error("TF_GPU_TILE_FAIL: "+message)

func _tile_id(region_id: int, pixel: Vector2i) -> int:
	return region_id*4+floori(float(pixel.y)/TILE)*2+floori(float(pixel.x)/TILE)

func _pack_tile(source: Image, slot: int) -> Image:
	var rect := Rect2i(Vector2i(slot%2,slot/2)*TILE,Vector2i(TILE,TILE))
	var tile := source.get_region(rect)
	return Image.create_from_data(TILE,TILE,false,Image.FORMAT_RGBA8,tile.get_data())

func _run() -> void:
	# Four authoritative RF regions; capacity fixture uses 64*4 layers.
	var maps: Array[Image]=[]
	var images: Array[Image]=[]
	var blank := Image.create_empty(TILE,TILE,false,Image.FORMAT_RGBA8)
	for layer in range(LAYERS):
		images.append(blank)
	for region_id in range(4):
		var image := Image.create_empty(REGION,REGION,false,Image.FORMAT_RF)
		image.fill(Color(-3.25+float(region_id)*1.375,0,0,1))
		for slot in range(4):
			var pixel := Vector2i(slot%2,slot/2)*TILE+Vector2i(7,11)
			image.set_pixelv(pixel,Color(0.125+float(region_id*4+slot)*0.03125,0,0,1))
			images[region_id*4+slot]=_pack_tile(image,slot)
		maps.append(image)
	var tiled := RenderingServer.texture_2d_layered_create(images,RenderingServer.TEXTURE_LAYERED_2D_ARRAY)
	if not tiled.is_valid():
		_check(false,"256-layer texture allocation")
		quit(1)
		return
	var last := RenderingServer.texture_2d_layer_get(tiled,LAYERS-1)
	_check(last!=null and last.get_size()==Vector2i(TILE,TILE) and last.get_data()==blank.get_data(),"last layer capacity/readback")
	var cases := [
		[Vector2i(100,100),Vector2i(101,101)],
		[Vector2i(255,255),Vector2i(256,255),Vector2i(255,256),Vector2i(256,256)],
		[Vector2i(511,100),Vector2i(512,100)],
		[Vector2i(511,511),Vector2i(512,511),Vector2i(511,512),Vector2i(512,512)]
	]
	for case_id in range(cases.size()):
		var dirty_regions: Dictionary={}
		var dirty_tiles: Dictionary={}
		for world: Vector2i in cases[case_id]:
			var region_id := floori(float(world.y)/REGION)*2+floori(float(world.x)/REGION)
			var local := Vector2i(posmod(world.x,REGION),posmod(world.y,REGION))
			var tile_id := _tile_id(region_id,local)
			maps[region_id].set_pixelv(local,Color(-17.0+float(case_id)*0.375+float(world.x%7)*0.03125,0,0,1))
			dirty_regions[region_id]=true
			dirty_tiles[tile_id]=true
		var submit_started := Time.get_ticks_usec()
		for tile_id: int in dirty_tiles:
			var image := _pack_tile(maps[ floori(float(tile_id)/4.0) ],tile_id%4)
			RenderingServer.texture_2d_update(tiled,image,tile_id)
		var submit_us := Time.get_ticks_usec()-submit_started
		# Read back all 16 active tiles, including those not updated.
		for region_id in range(4):
			for slot in range(4):
				var expected := _pack_tile(maps[region_id],slot)
				var actual := RenderingServer.texture_2d_layer_get(tiled,region_id*4+slot)
				_check(actual!=null and actual.get_format()==Image.FORMAT_RGBA8 and actual.get_data()==expected.get_data(),"tile bytes case %d region %d slot %d"%[case_id,region_id,slot])
		var old_bytes := dirty_regions.size()*REGION*REGION*4
		var new_bytes := dirty_tiles.size()*TILE*TILE*4
		_check(dirty_regions.size()==[1,1,2,4][case_id] and dirty_tiles.size()==[1,4,2,4][case_id],"dirty mapping")
		print("TF_GPU_TILE_CASE_OK case=",case_id," regions=",dirty_regions.size()," tiles=",dirty_tiles.size()," full_bytes=",old_bytes," tiled_bytes=",new_bytes," submit_us=",submit_us)
	RenderingServer.free_rid(tiled)
	if not _failed:
		print("TF_GPU_TILE_CAPACITY_OK layers=256 exact=true")
	quit(1 if _failed else 0)
