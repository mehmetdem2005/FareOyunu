extends "res://vertex_walk.gd"
const Stencil=preload("res://mobile_v6_stencil.gdshader")
const HoleFree=preload("res://mobile_v6_holefree.gdshader")
const Fused=preload("res://mobile_v6_fused.gdshader")
var reuse_button: Button

# Never use the hole-free variant for editable or unverified data.
# Decode raw RF bits, not float numerical values (control data may be NaN).
func _verify_hole_free() -> Dictionary:
	if Engine.is_editor_hint() or terrain.data.get_region_count()!=16 or terrain.region_size!=512:
		return {"ok":false,"reason":"immutable 16-region fixture required"}
	var checked:=0
	for z in range(4):
		for x in range(4):
			var r: Terrain3DRegion=terrain.data.get_region(Vector2i(x,z))
			if r==null or r.control_map==null or r.control_map.get_format()!=Image.FORMAT_RF:
				return {"ok":false,"reason":"missing RF control"}
			var raw:=r.control_map.get_data().to_int32_array()
			if raw.size()!=512*512:
				return {"ok":false,"reason":"control size"}
			for bits in raw:
				if (bits & 4)!=0:
					return {"ok":false,"reason":"hole found"}
			checked+=raw.size()
	return {"ok":true,"samples":checked}

func _ready() -> void:
	super._ready()
	if not is_instance_valid(render_button):
		return
	reuse_button=_button(render_button.get_parent(),"RF stencil / kontrol A/B",run_reuse)
	if OS.get_environment("STOCK_REUSE_CI")=="1":
		run_reuse.call_deferred()

func run_reuse() -> void:
	if native_active or running or diagnostic.active:
		return
	var ci_test:=OS.get_environment("STOCK_REUSE_CI")=="1"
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
	if terrain.region_size!=512 or not is_equal_approx(terrain.vertex_spacing,.25) or terrain.tessellation_level!=0:
		status.text="512 / 0.25 / tessellation 0 gerekli."
		if ci_test:
			get_tree().quit(1)
		return
	var verified:=_verify_hole_free()
	print("STOCK_REUSE_CONTROL ",JSON.stringify(verified))
	if not verified.get("ok",false):
		status.text="Kontrol haritası doğrulanmadı; shader değişmedi."
		if ci_test:
			get_tree().quit(1)
		return
	native_active=true
	var controls: Array[Button]=[start_button,profile_choice,diagnostic_button,moving_button,native_button,render_button,material_button,vertex_button,reuse_button,copy_button]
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
	var cases: Array[String]=["A_v2","B_stencil","C_holefree","D_direct","E_fused","F_v2_repeat"]
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(256,256,PI*.25),Vector3(3,3,PI),Vector3(509,509,0),Vector3(127.75,128,PI*.5),Vector3(128.125,127.875,PI*.75),Vector3(280.125,55.125,PI)]
	var reference: Array[Image]=[]
	var rows: Array[Dictionary]=[]
	var checks: Array[Dictionary]=[]
	var repeat_ok:=true
	for kind in cases:
		status.text="RF A/B: "+kind
		match kind:
			"B_stencil":
				_render_shader(Stencil)
			"C_holefree":
				_render_shader(HoleFree)
			"D_direct":
				_render_shader(Direct)
			"E_fused":
				_render_shader(Fused)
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
				print("STOCK_REUSE_VISUAL ",JSON.stringify(check))
		panel.show()
		stick.show()
		if kind=="F_v2_repeat":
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
		# Independent moving route: same world-space path, same duration, no readback.
		var motion: Array[float]=[]
		var motion_prims: Array[float]=[]
		var motion_start:=Time.get_ticks_usec()
		var motion_last:=motion_start
		while true:
			await get_tree().process_frame
			var now:=Time.get_ticks_usec()
			var elapsed:=float(now-motion_start)/1000000.0
			motion.append(float(now-motion_last)/1000.0)
			motion_last=now
			motion_prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			if elapsed>=(4.0 if ci_test else 12.0) and motion.size()>=20:
				break
			_pose(280+8*sin(elapsed*.35),55+elapsed*6,PI+.18*sin(elapsed*.45))
		row["moving_fps"]=1000.0/float(diagnostic._avg(motion))
		row["moving_p95_ms"]=diagnostic._p95(motion)
		row["moving_primitives"]=diagnostic._avg(motion_prims)
		row["moving_frames_ms"]=motion
		rows.append(row)
		print("STOCK_REUSE_CASE ",JSON.stringify(row))
	vp.scaling_3d_scale=saved_scale
	_profile_changed(saved_profile)
	terrain.set_meta("stock_native_mode",saved_mode)
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var complete: bool=rows.size()==6 and checks.size()==35 and repeat_ok
	var payload: Dictionary={"schema":"stock-reuse-v6","complete":complete,"cases":rows,"visuals":checks,"world":fixture,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"viewport":[vp.size.x,vp.size.y],"godot":Engine.get_version_info(),"ci_software":ci_test,"native_mode":2,"source_albedo_bytes":a.bytes,"source_normal_bytes":n.bytes,"verified_control_samples":verified.samples,"extra_height_cache_bytes":0}
	report_text=JSON.stringify(payload)
	var file:=FileAccess.open("user://Terrain3D_reuse_v6.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	for b in controls:
		b.disabled=false
	copy_button.disabled=file==null
	native_active=false
	status.text="RF A/B: %d/6 · JSON kopyala"%rows.size()
	print("STOCK_REUSE_DONE cases=",rows.size()," complete=",complete," saved=",file!=null)
	if ci_test:
		get_tree().quit(0 if complete and file!=null else 1)
