extends "res://raw_surface_walk.gd"

var bounds_button: Button
var bounds_ready:=false
var bounds_enabled:=false

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(camera):
		return
	bounds_button=_button(render_button.get_parent(),"Yerel sınırlar: kapalı",_toggle_bounds)
	bounds_button.disabled=not static_verified.get("ok",false)

func _build_bounds() -> bool:
	if bounds_ready:
		return true
	if not static_verified.get("ok",false):
		return false
	# Validate complete real dense grid, no editor dummies.
	var mapping: PackedInt32Array=terrain.data.get_region_map()
	if mapping.size()!=1024:
		return false
	var seen: Dictionary={}
	for z in range(32):
		for x in range(32):
			var layer:=mapping[z*32+x]
			if x>=16 and x<20 and z>=16 and z<20:
				if layer<1 or layer>16 or seen.has(layer):
					return false
				seen[layer]=true
			elif layer!=0:
				return false
	var ranges:=PackedFloat32Array()
	ranges.resize(2048)
	for i in range(0,2048,2):
		ranges[i]=INF
		ranges[i+1]=-INF
	for rz in range(4):
		for rx in range(4):
			var region: Terrain3DRegion=terrain.data.get_region(Vector2i(rx,rz))
			if region==null or region.height_map==null or region.height_map.get_format()!=Image.FORMAT_RF or region.height_map.get_size()!=Vector2i(512,512):
				return false
			var values:=region.height_map.get_data().to_float32_array()
			if values.size()!=262144:
				return false
			for bz in range(8):
				for bx in range(8):
					var lo:=INF
					var hi:=-INF
					for z in range(bz*64,(bz+1)*64):
						for x in range(bx*64,(bx+1)*64):
							var h:=values[z*512+x]
							if not is_finite(h):
								return false
							lo=minf(lo,h)
							hi=maxf(hi,h)
					var i:=((rz*8+bz)*32+rx*8+bx)*2
					ranges[i]=lo
					ranges[i+1]=hi
	terrain.set_meta("mobile_tight_height_ranges",ranges)
	bounds_ready=true
	print("STOCK_TIGHT_BOUNDS_READY blocks=1024 bytes=8192 samples=4194304")
	return true

func _set_bounds(enabled: bool) -> void:
	bounds_enabled=enabled
	terrain.set_meta("stock_static_bounds_verified",enabled)
	terrain.set_meta("stock_native_mode",7 if enabled else 3)
	# Rebuild mesh instances when switching only, guaranteeing old custom
	# AABBs cannot survive a rollback even for stationary cameras.
	terrain.mesh_lods=5
	terrain.mesh_lods=4
	if is_instance_valid(bounds_button):
		bounds_button.text="Yerel sınırlar: açık" if enabled else "Yerel sınırlar: kapalı"

func _toggle_bounds() -> void:
	if running or native_active or diagnostic.active:
		return
	if not bounds_enabled and not _build_bounds():
		status.text="Yerel sınırlar doğrulanamadı."
		return
	_set_bounds(not bounds_enabled)
	status.text="Yerel sınırlar açık" if bounds_enabled else "Orijinal sınırlar"

func start() -> void:
	shader_guard["tight_bounds_requested"]=bounds_enabled
	super.start()
	if running and is_instance_valid(bounds_button):
		bounds_button.disabled=true

func finish() -> void:
	super.finish()
	if is_instance_valid(bounds_button):
		bounds_button.disabled=not static_verified.get("ok",false)

func _smoke() -> void:
	if not _build_bounds():
		push_error("STOCK_GRASS_FAIL tight bounds guard")
		get_tree().quit(1)
		return
	var panel:=hud.get_parent().get_parent() as Control
	panel.hide()
	stick.hide()
	albedo_only=false
	static_enabled=true
	_apply_material()
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(3,3,PI),Vector3(509,509,0)]
	for pose in poses:
		_pose(pose.x,pose.y,pose.z)
		_set_bounds(false)
		await _settle()
		var original:=await _image()
		var old_draws:=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var old_prims:=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		_set_bounds(true)
		await _settle()
		var candidate:=await _image()
		var diff:=_diff(original,candidate)
		var native: Dictionary=terrain.get_meta("stock_native_stats",{})
		diff["old_draws"]=old_draws
		diff["new_draws"]=Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		diff["old_primitives"]=old_prims
		diff["new_primitives"]=Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		diff["tight_bounds"]=native.get("tight_bounds",0)
		print("STOCK_TIGHT_BOUNDS_VISUAL ",JSON.stringify(diff))
		if int(diff.get("max_delta",999))>1 or int(native.get("tight_bounds",0))<=0:
			push_error("STOCK_GRASS_FAIL tight bounds mismatch")
			get_tree().quit(1)
			return
	_set_bounds(false)
	panel.show()
	stick.show()
	await super._smoke()
