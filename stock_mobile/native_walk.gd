extends "res://valley_walk.gd"

var native_button: Button
var native_active:=false
var native_ci:=false
var render_button: Button
var packed_cache: Texture2DArray
const V3=preload("res://mobile_v3_endpoint.gdshader")
const Packed=preload("res://mobile_v3_packed.gdshader")
const Flat=preload("res://mobile_v3_flat_probe.gdshader")
const Unlit=preload("res://mobile_v3_unlit_probe.gdshader")

func _ready() -> void:
	super._ready()
	if not is_instance_valid(terrain) or not is_instance_valid(moving_button):
		return
	# Upstream behavior remains default until explicit opt-in.
	terrain.set_meta("stock_native_mode",0)
	native_button=_button(moving_button.get_parent(),"Native clipmap A/B",run_native)
	render_button=_button(moving_button.get_parent(),"60 FPS render A/B",run_render_budget)
	native_ci=OS.get_environment("STOCK_NATIVE_CI")=="1"
	if OS.get_environment("STOCK_PACK_BAKE_CI")=="1":
		bake_triplets.call_deferred()
	elif OS.get_environment("STOCK_RENDER_BUDGET_CI")=="1":
		run_render_budget.call_deferred()
	if native_ci:
		run_native.call_deferred()

func _input(event: InputEvent) -> void:
	if not native_active:
		super._input(event)

func start() -> void:
	if not native_active:
		super.start()

func _walk(delta: float) -> void:
	if not native_active:
		super._walk(delta)

func _pose(x: float,z: float,angle: float) -> void:
	var h: float=terrain.data.get_height(Vector3(x,0,z))
	camera.position=Vector3(x,h+1.7,z)
	camera.rotation=Vector3(-.06,angle,0)

func _settle() -> void:
	for i in range(3):
		await get_tree().physics_frame
	for i in range(3):
		await RenderingServer.frame_post_draw

func _image() -> Image:
	await RenderingServer.frame_post_draw
	var im:=get_viewport().get_texture().get_image()
	im.convert(Image.FORMAT_RGB8)
	return im

func _diff(a: Image,b: Image) -> Dictionary:
	var aa:=a.get_data()
	var bb:=b.get_data()
	if a.get_size()!=b.get_size() or aa.size()!=bb.size():
		return {"ok":false,"reason":"size"}
	var changed:=0
	var max_delta:=0
	var sum:=0
	# Native byte-array equality avoids millions of interpreted per-channel
	# operations on the phone. Only inspect blocks which actually differ.
	if aa!=bb:
		const BLOCK:=4096
		for first in range(0,aa.size(),BLOCK):
			var end:=mini(first+BLOCK,aa.size())
			if aa.slice(first,end)==bb.slice(first,end):
				continue
			for i in range(first,end):
				var v:=absi(int(aa[i])-int(bb[i]))
				changed+=int(v>0)
				max_delta=maxi(max_delta,v)
				sum+=v
	return {"ok":changed==0,"changed_channels":changed,"max_delta":max_delta,"mean_delta":float(sum)/maxi(aa.size(),1),"channels":aa.size()}

func run_native() -> void:
	if native_active or running or diagnostic.active:
		return
	native_active=true
	start_button.disabled=true
	profile_choice.disabled=true
	diagnostic_button.disabled=true
	moving_button.disabled=true
	native_button.disabled=true
	render_button.disabled=true
	copy_button.disabled=true
	stick.reset()
	var panel:=hud.get_parent().get_parent() as Control
	var saved_pose:=camera.global_transform
	var saved_profile:=profile
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var saved_collision: int=terrain.collision_mode
	_profile_changed(0)
	terrain.collision_mode=1
	var vp:=get_viewport()
	var rid:=vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var failure: String=""
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(256,256,PI*.25),Vector3(3,3,PI),Vector3(509,509,0),Vector3(127.75,128,PI*.5)]
	var images: Array[Image]=[]
	# The bake computes exact RF region height ranges; this route never edits them.
	terrain.set_meta("stock_static_bounds_verified",true)
	for mode in [0,1,2,3,7,0]:
		status.text="Native A/B: %d/6 · mode %d"%[rows.size()+1,mode]
		terrain.set_meta("stock_native_mode",mode)
		# Full image comparison; UI hidden, no readback in timing interval.
		panel.hide()
		stick.hide()
		for p in poses:
			_pose(p.x,p.y,p.z)
			await _settle()
			var im: Image=await _image()
			if rows.is_empty():
				images.append(im)
			else:
				var check: Dictionary=_diff(images[poses.find(p)],im)
				check["mode"]=mode
				check["pose"]=[p.x,p.y,p.z]
				visuals.append(check)
				print("STOCK_NATIVE_VISUAL ",JSON.stringify(check))
				if not check.ok:
					failure="visual mismatch mode "+str(mode)
		panel.show()
		stick.show()
		_pose(280,55,PI)
		await _settle()
		var initial: Dictionary=terrain.get_meta("stock_native_stats",{})
		if initial.is_empty() or int(initial.get("mode",-1))!=mode:
			failure="native binary missing or mode not applied"
			break
		var frames_ms: Array[float]=[]
		var primitives: Array[float]=[]
		var draws: Array[float]=[]
		var physics: Array[float]=[]
		var gpu_ms: Array[float]=[]
		var cpu_ms: Array[float]=[]
		var start_us:=Time.get_ticks_usec()
		var last_us:=start_us
		var seconds_limit: float=5.0 if native_ci else 20.0
		while true:
			await get_tree().process_frame
			var now:=Time.get_ticks_usec()
			var time_s:=float(now-start_us)/1000000.0
			frames_ms.append(float(now-last_us)/1000.0)
			last_us=now
			primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
			var gt:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var ct:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(gt) and gt>0.0:
				gpu_ms.append(gt)
			if is_finite(ct) and ct>0.0:
				cpu_ms.append(ct)
			if time_s>=seconds_limit:
				break
			_pose(280+8*sin(time_s*.35),55+time_s*6,PI+.18*sin(time_s*.45))
		var stats: Dictionary=terrain.get_meta("stock_native_stats",{})
		var mean: float=float(diagnostic._avg(frames_ms))
		var row: Dictionary={"mode":mode,"fps":1000.0/mean,"frame_mean_ms":mean,"p95_ms":diagnostic._p95(frames_ms),"max_ms":frames_ms.max(),"primitives_mean":diagnostic._avg(primitives),"draws_mean":diagnostic._avg(draws),"physics_mean_ms":diagnostic._avg(physics),"gpu_ms":diagnostic._avg(gpu_ms),"gpu_n":gpu_ms.size(),"cpu_ms":diagnostic._avg(cpu_ms),"native":stats,"transform_writes_delta":int(stats.get("transform_writes",0))-int(initial.get("transform_writes",0)),"transform_skipped_delta":int(stats.get("transform_skipped",0))-int(initial.get("transform_skipped",0)),"frame_ms":frames_ms}
		rows.append(row)
		print("STOCK_NATIVE_CASE ",JSON.stringify(row))
		if mode in [1,3,7] and row.transform_skipped_delta<=0:
			failure="no redundant transforms skipped"
		if mode in [2,3,7] and int(stats.get("culled",0))<=0:
			failure="no empty segments culled"
		if mode==7 and int(stats.get("local_bounds",0))<=0:
			failure="no local height bounds applied"
		if not failure.is_empty():
			break
	terrain.set_meta("stock_native_mode",0)
	terrain.remove_meta("stock_static_bounds_verified")
	_profile_changed(saved_profile)
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var result: Dictionary={"schema":"stock-native-ab-v1","complete":rows.size()==6 and failure.is_empty(),"failure":failure,"cases":rows,"visuals":visuals,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"viewport":[vp.size.x,vp.size.y],"world":fixture,"ci_software":native_ci}
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_native_ab.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	status.text="Native A/B: "+str(rows.size())+"/6 · JSON kopyala"
	start_button.disabled=false
	profile_choice.disabled=false
	diagnostic_button.disabled=false
	moving_button.disabled=false
	native_button.disabled=false
	render_button.disabled=false
	copy_button.disabled=file==null
	native_active=false
	print("STOCK_NATIVE_DONE cases=",rows.size()," complete=",result.complete," saved=",file!=null)
	if native_ci:
		get_tree().quit(0 if result.complete and file!=null else 1)

# Static fixture only. All 3 channels contain ORIGINAL 32-bit height samples,
# not a quantized normal. Region borders read the adjacent region's first sample.
func bake_triplets() -> void:
	var src: Array[PackedFloat32Array]=[]
	var size: int=terrain.region_size
	if size!=512 or terrain.data.get_region_count()!=16:
		get_tree().quit(1)
		return
	for rz in range(4):
		for rx in range(4):
			var region: Terrain3DRegion=terrain.data.get_region(Vector2i(rx,rz))
			if region==null or region.height_map.get_format()!=Image.FORMAT_RF:
				push_error("STOCK_PACK_FAIL source format")
				get_tree().quit(1)
				return
			var h:=region.height_map.get_data().to_float32_array()
			if h.size()!=size*size:
				push_error("STOCK_PACK_FAIL source size")
				get_tree().quit(1)
				return
			src.append(h)
	var images: Array[Image]=[]
	for rz in range(4):
		for rx in range(4):
			var values:=PackedFloat32Array()
			values.resize(size*size*4)
			var index:=rx+rz*4
			var heights: PackedFloat32Array=src[index]
			for z in range(size):
				for x in range(size):
					var i:=z*size+x
					var p:=i*4
					values[p]=heights[i]
					values[p+1]=heights[i+1] if x+1<size else (src[index+1][z*size] if rx<3 else 0.0)
					values[p+2]=heights[i+size] if z+1<size else (src[index+4][x] if rz<3 else 0.0)
					values[p+3]=0.0
			images.append(Image.create_from_data(size,size,false,Image.FORMAT_RGBAF,values.to_byte_array()))
	var arr:=Texture2DArray.new()
	var err:=arr.create_from_images(images)
	if err!=OK:
		push_error("STOCK_PACK_FAIL texture array "+str(err))
		get_tree().quit(1)
		return
	err=ResourceSaver.save(arr,"res://valley_height_triplets.res",ResourceSaver.FLAG_COMPRESS)
	print("STOCK_PACK_BAKED ok=",err==OK," layers=",arr.get_layers()," bytes=",size*size*16*16)
	get_tree().quit(0 if err==OK else 1)

func _render_shader(shader: Shader,cache: bool=false) -> bool:
	terrain.material.shader_override_enabled=false
	terrain.material.shader_override=shader.duplicate()
	terrain.material.shader_override_enabled=true
	terrain.material.set_shader_param("macro_variation_enabled",false)
	if cache:
		terrain.material.set_shader_param("stock_triplets",packed_cache)
	return true

func run_render_budget() -> void:
	if native_active or running or diagnostic.active:
		return
	native_active=true
	var test_ci:=OS.get_environment("STOCK_RENDER_BUDGET_CI")=="1"
	var saved_profile:=profile
	var saved_pose:=camera.global_transform
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var saved_collision: int=terrain.collision_mode
	var saved_mode: int=terrain.get_meta("stock_native_mode",0)
	var vp:=get_viewport()
	var saved_scale:=vp.scaling_3d_scale
	var rid:=vp.get_viewport_rid()
	var panel:=hud.get_parent().get_parent() as Control
	start_button.disabled=true
	profile_choice.disabled=true
	diagnostic_button.disabled=true
	moving_button.disabled=true
	native_button.disabled=true
	render_button.disabled=true
	copy_button.disabled=true
	stick.reset()
	var rd:=RenderingServer.get_rendering_device()
	# The 64 MiB RGBA32F cache did not beat V2 in software Vulkan.
	# Do not allocate it on Android by default; retain full RF precision.
	packed_cache=null
	var packed_allowed: bool=OS.get_name()!="Android" or OS.get_environment("STOCK_ALLOW_PACKED_MOBILE")=="1"
	var packed_supported: bool=packed_allowed and rd!=null and rd.texture_is_format_supported_for_usage(RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT,RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT)
	var packed_reason: String="disabled on Android: experimental 64 MiB cache" if not packed_allowed else "packed format/cache unavailable"
	if packed_supported and ResourceLoader.exists("res://valley_height_triplets.res"):
		packed_cache=load("res://valley_height_triplets.res") as Texture2DArray
	packed_supported=packed_supported and packed_cache!=null and packed_cache.get_layers()==16 and packed_cache.get_width()==512 and packed_cache.get_height()==512 and packed_cache.get_format()==Image.FORMAT_RGBAF
	terrain.set_meta("stock_native_mode",3)
	terrain.collision_mode=1
	var cases: Array[Dictionary]=[
		{"id":"A_v2","shader":"v2","mesh":48,"lod":7,"scale":1.0,"visible":true},
		{"id":"B_endpoint","shader":"v3","mesh":48,"lod":7,"scale":1.0,"visible":true},
		{"id":"C_packed","shader":"packed","mesh":48,"lod":7,"scale":1.0,"visible":true},
		{"id":"D_flat_lit_probe","shader":"flat","mesh":48,"lod":7,"scale":1.0,"visible":true},
		{"id":"E_unlit_probe","shader":"unlit","mesh":48,"lod":7,"scale":1.0,"visible":true},
		{"id":"F_v3_mesh32_probe","shader":"v3","mesh":32,"lod":8,"scale":1.0,"visible":true},
		{"id":"G_v3_mesh16_probe","shader":"v3","mesh":16,"lod":9,"scale":1.0,"visible":true},
		{"id":"H_v3_scale75_probe","shader":"v3","mesh":48,"lod":7,"scale":.75,"visible":true},
		{"id":"I_hidden_probe","shader":"v3","mesh":48,"lod":7,"scale":1.0,"visible":false},
		{"id":"J_v2_repeat","shader":"v2","mesh":48,"lod":7,"scale":1.0,"visible":true}
	]
	var data: Array[Dictionary]=[]
	var images: Array[Image]=[]
	var visuals: Array[Dictionary]=[]
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(127.75,128,PI*.5),Vector3(509,509,0)]
	var failed: String=""
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for c in cases:
		if c.shader=="packed" and not packed_supported:
			data.append({"id":c.id,"skipped":true,"reason":packed_reason})
			if test_ci:
				failed="packed fixture unsupported"
			continue
		status.text="Render A/B: "+str(c.id)
		terrain.visible=true
		terrain.mesh_size=int(c.mesh)
		terrain.mesh_lods=int(c.lod)
		vp.scaling_3d_scale=float(c.scale)
		match c.shader:
			"v2":
				MobileProfile.apply(terrain,"v2")
			"v3":
				_render_shader(V3)
			"packed":
				_render_shader(Packed,true)
			"flat":
				_render_shader(Flat)
			"unlit":
				_render_shader(Unlit)
		terrain.visible=bool(c.visible)
		if c.id in ["A_v2","B_endpoint","C_packed","J_v2_repeat"]:
			panel.hide()
			stick.hide()
			for i in range(poses.size()):
				var p:=poses[i]
				_pose(p.x,p.y,p.z)
				await _settle()
				var im: Image=await _image()
				if c.id=="A_v2":
					images.append(im)
				else:
					var diff: Dictionary=_diff(images[i],im)
					diff["case"]=c.id
					diff["pose"]=i
					visuals.append(diff)
					print("STOCK_RENDER_VISUAL ",JSON.stringify(diff))
					# No silent visual degradation. Report byte equality and reject
					# changes greater than rounding noise (one RGB byte).
					if int(diff.get("max_delta",999))>1:
						failed="visual mismatch "+str(c.id)
			panel.show()
			stick.show()
		_pose(280,55,PI)
		var warm:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-warm<2000000:
			await get_tree().process_frame
		var fr: Array[float]=[]
		var gp: Array[float]=[]
		var cp: Array[float]=[]
		var prim: Array[float]=[]
		var dr: Array[float]=[]
		var start:=Time.get_ticks_usec()
		var last:=start
		while Time.get_ticks_usec()-start<(2000000 if test_ci else 6000000) or fr.size()<12:
			await get_tree().process_frame
			var now:=Time.get_ticks_usec()
			fr.append(float(now-last)/1000.0)
			last=now
			var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var cpu:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(g) and g>0:
				gp.append(g)
			if is_finite(cpu) and cpu>0:
				cp.append(cpu)
			prim.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			dr.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var row: Dictionary=c.duplicate()
		var mean: float=diagnostic._avg(fr)
		row.merge({"fps":1000.0/mean,"mean_ms":mean,"p95_ms":diagnostic._p95(fr),"max_ms":fr.max(),"frames":fr.size(),"gpu_ms":diagnostic._avg(gp),"gpu_n":gp.size(),"cpu_ms":diagnostic._avg(cp),"cpu_n":cp.size(),"primitives":diagnostic._avg(prim),"draws":diagnostic._avg(dr),"native_stats":terrain.get_meta("stock_native_stats",{}),"frame_ms":fr})
		data.append(row)
		print("STOCK_RENDER_CASE ",JSON.stringify(row))
	vp.scaling_3d_scale=saved_scale
	_profile_changed(saved_profile)
	terrain.set_meta("stock_native_mode",saved_mode)
	packed_cache=null
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var result: Dictionary={"schema":"stock-render-budget-v1","complete":data.size()==cases.size() and failed.is_empty(),"failure":failed,"cases":data,"visuals":visuals,"packed_supported":packed_supported,"packed_allowed":packed_allowed,"packed_bytes":67108864,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"viewport":[vp.size.x,vp.size.y],"ci_software":test_ci}
	report_text=JSON.stringify(result)
	var file:=FileAccess.open("user://Terrain3D_render_budget.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	status.text="Render A/B: "+str(data.size())+"/10 · JSON kopyala"
	start_button.disabled=false
	profile_choice.disabled=false
	diagnostic_button.disabled=false
	moving_button.disabled=false
	native_button.disabled=false
	render_button.disabled=false
	copy_button.disabled=file==null
	native_active=false
	print("STOCK_RENDER_DONE cases=",data.size()," complete=",result.complete," saved=",file!=null)
	if test_ci:
		get_tree().quit(0 if result.complete and file!=null else 1)
