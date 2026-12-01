extends "res://native_walk.gd"
const Direct=preload("res://mobile_v4_direct.gdshader")
const Constant=preload("res://mobile_v4_constant.gdshader")
var material_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(render_button):
		return
	material_button=_button(render_button.get_parent(),"Malzeme darboğazı A/B",run_material)
	if OS.get_environment("STOCK_MATERIAL_CI")=="1":
		run_material.call_deferred()

# Strictly a fixture specialization. Reject every non-constant image and mip.
func _constant_image(tex: Texture2D) -> Dictionary:
	if tex==null:
		return {"ok":false}
	var im:=tex.get_image()
	if im==null or im.is_empty() or im.get_format()!=Image.FORMAT_RGBA8:
		return {"ok":false}
	var bytes:=im.get_data()
	if bytes.size()<4 or bytes.size()%4!=0:
		return {"ok":false}
	for i in range(4,bytes.size()):
		if bytes[i]!=bytes[i%4]:
			return {"ok":false}
	return {"ok":true,"color":im.get_pixel(0,0),"bytes":bytes.size()}

func run_material() -> void:
	if native_active or running or diagnostic.active:
		return
	var ci_test:=OS.get_environment("STOCK_MATERIAL_CI")=="1"
	if terrain.assets.get_texture_count()!=1:
		status.text="Tek malzeme gerekli; normal shader korunuyor."
		if ci_test:
			get_tree().quit(1)
		return
	var asset: Terrain3DTextureAsset=terrain.assets.get_texture_asset(0)
	var a: Dictionary=_constant_image(asset.albedo_texture)
	var n: Dictionary=_constant_image(asset.normal_texture)
	if not a.ok or not n.ok:
		status.text="Sabit doku değil; optimizasyon uygulanmadı."
		if ci_test:
			get_tree().quit(1)
		return
	var ac: Color=a.color
	ac=ac.srgb_to_linear()
	var nc: Color=n.color
	native_active=true
	var controls: Array[Button]=[start_button,profile_choice,diagnostic_button,moving_button,native_button,render_button,material_button,copy_button]
	for b in controls:
		b.disabled=true
	stick.reset()
	var saved_profile:=profile
	var saved_mode: int=terrain.get_meta("stock_native_mode",0)
	var saved_collision: int=terrain.collision_mode
	var saved_pose:=camera.global_transform
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var vp:=get_viewport()
	var saved_scale:=vp.scaling_3d_scale
	var rid:=vp.get_viewport_rid()
	var panel:=hud.get_parent().get_parent() as Control
	terrain.set_meta("stock_native_mode",2)
	terrain.visible=true
	terrain.mesh_size=48
	terrain.mesh_lods=7
	terrain.collision_mode=1
	vp.scaling_3d_scale=1.0
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var cases: Array[String]=["A_v2","B_single","C_direct","D_uniform","E_v2_repeat"]
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(256,256,PI*.25),Vector3(3,3,PI),Vector3(509,509,0),Vector3(127.75,128,PI*.5)]
	var reference: Array[Image]=[]
	var rows: Array[Dictionary]=[]
	var checks: Array[Dictionary]=[]
	var repeat_ok:=true
	for kind in cases:
		status.text="Malzeme A/B: "+kind
		match kind:
			"B_single":
				MobileProfile.apply(terrain,"single")
			"C_direct":
				_render_shader(Direct)
			"D_uniform":
				_render_shader(Constant)
				terrain.material.set_shader_param("stock_constant_albedo",Vector4(ac.r,ac.g,ac.b,ac.a))
				terrain.material.set_shader_param("stock_constant_normal",Vector4(nc.r,nc.g,nc.b,nc.a))
			_:
				MobileProfile.apply(terrain,"v2")
		var visual_ok:=true
		panel.hide()
		stick.hide()
		for i in range(poses.size()):
			var p:=poses[i]
			_pose(p.x,p.y,p.z)
			await _settle()
			var im:=await _image()
			if kind=="A_v2":
				reference.append(im)
			else:
				var check:=_diff(reference[i],im)
				check["case"]=kind
				check["pose"]=i
				var equal: bool=int(check.get("max_delta",999))<=1
				visual_ok=visual_ok and equal
				check["within_one_byte"]=equal
				checks.append(check)
				print("STOCK_MATERIAL_VISUAL ",JSON.stringify(check))
		panel.show()
		stick.show()
		if kind=="E_v2_repeat":
			repeat_ok=visual_ok
		_pose(280,55,PI)
		var warm:=Time.get_ticks_usec()
		while Time.get_ticks_usec()-warm<2000000:
			await get_tree().process_frame
		var fr: Array[float]=[]
		var gp: Array[float]=[]
		var cp: Array[float]=[]
		var prim: Array[float]=[]
		var dr: Array[float]=[]
		var begin:=Time.get_ticks_usec()
		var last:=begin
		while Time.get_ticks_usec()-begin<(4000000 if ci_test else 12000000) or fr.size()<20:
			await get_tree().process_frame
			var now:=Time.get_ticks_usec()
			fr.append(float(now-last)/1000.0)
			last=now
			var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var c:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(g) and g>0.0:
				gp.append(g)
			if is_finite(c) and c>0.0:
				cp.append(c)
			prim.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			dr.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var mean: float=diagnostic._avg(fr)
		var row: Dictionary={"id":kind,"fps":1000.0/mean,"mean_ms":mean,"p95_ms":diagnostic._p95(fr),"gpu_ms":diagnostic._avg(gp),"gpu_n":gp.size(),"cpu_ms":diagnostic._avg(cp),"cpu_n":cp.size(),"primitives":diagnostic._avg(prim),"draws":diagnostic._avg(dr),"visual_ok":visual_ok,"frames":fr.size(),"frame_ms":fr}
		rows.append(row)
		print("STOCK_MATERIAL_CASE ",JSON.stringify(row))
	vp.scaling_3d_scale=saved_scale
	_profile_changed(saved_profile)
	terrain.set_meta("stock_native_mode",saved_mode)
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var complete: bool=rows.size()==5 and checks.size()==20 and repeat_ok
	var payload: Dictionary={"schema":"stock-material-v4","complete":complete,"cases":rows,"visuals":checks,"world":fixture,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"viewport":[vp.size.x,vp.size.y],"godot":Engine.get_version_info(),"ci_software":ci_test,"native_mode":2,"source_albedo_bytes":a.bytes,"source_normal_bytes":n.bytes}
	report_text=JSON.stringify(payload)
	var file:=FileAccess.open("user://Terrain3D_material_v4.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	for b in controls:
		b.disabled=false
	copy_button.disabled=file==null
	native_active=false
	status.text="Malzeme A/B: %d/5 · JSON kopyala"%rows.size()
	print("STOCK_MATERIAL_DONE cases=",rows.size()," complete=",complete," saved=",file!=null)
	if ci_test:
		get_tree().quit(0 if complete and file!=null else 1)
