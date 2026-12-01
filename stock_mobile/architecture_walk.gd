extends "res://native_walk.gd"
const Baked=preload("res://baked_quadtree.gd")
var architecture_button: Button

func _ready() -> void:
	super._ready()
	if not is_instance_valid(render_button):
		return
	architecture_button=_button(render_button.get_parent(),"Yeni arazi mimarisi A/B",run_architecture)
	if OS.get_environment("STOCK_ARCH_CI")=="1":
		run_architecture.call_deferred()

func run_architecture() -> void:
	if native_active or running or diagnostic.active:
		return
	native_active=true
	var test_ci:=OS.get_environment("STOCK_ARCH_CI")=="1"
	var buttons: Array[Button]=[start_button,profile_choice,diagnostic_button,moving_button,native_button,render_button,architecture_button,copy_button]
	for b in buttons:
		b.disabled=true
	stick.reset()
	var saved_profile:=profile
	var saved_pose:=camera.global_transform
	var saved_yaw:=yaw
	var saved_pitch:=pitch
	var saved_mode: int=terrain.get_meta("stock_native_mode",0)
	var saved_collision: int=terrain.collision_mode
	var vp:=get_viewport()
	var scale:=vp.scaling_3d_scale
	var rid:=vp.get_viewport_rid()
	var panel:=hud.get_parent().get_parent() as Control
	_profile_changed(0)
	terrain.set_meta("stock_native_mode",2)
	terrain.collision_mode=1
	vp.scaling_3d_scale=1.0
	var seconds:=6.0 if test_ci else 18.0
	var poses: Array[Vector3]=[Vector3(280,55,PI),Vector3(256,256,PI*.25),Vector3(3,3,PI),Vector3(509,509,0),Vector3(127.75,128,PI*.5)]
	var baked:=Baked.new()
	var before:=Performance.get_monitor(Performance.MEMORY_STATIC)
	var init_start:=Time.get_ticks_usec()
	var ready: bool=baked.initialize(terrain,self)
	var init_ms:=float(Time.get_ticks_usec()-init_start)/1000.0
	var warm_start:=Time.get_ticks_usec()
	var required: Dictionary={}
	if ready:
		# Prewarm every sampled route cell, but time any unexpected cache misses too.
		for p in poses:
			required.merge(baked.plan(baked.cell_at(Vector3(p.x,0,p.y))))
		for t in range(ceili(seconds*20.0)+1):
			var e:=float(t)/20.0
			required.merge(baked.plan(baked.cell_at(Vector3(280+8*sin(e*.35),0,55+e*6))))
		if required.is_empty() or not baked.error.is_empty():
			ready=false
		var done:=0
		for key in required:
			if not ready:
				break
			if not baked.build(key):
				ready=false
				break
			done+=1
			if done%4==0:
				status.text="Hazır mesh: %d/%d"%[done,required.size()]
				await get_tree().process_frame
	var warm_ms:=float(Time.get_ticks_usec()-warm_start)/1000.0
	var after:=Performance.get_monitor(Performance.MEMORY_STATIC)
	var prep: Dictionary={"ok":ready,"error":baked.error,"init_ms":init_ms,"warm_wall_ms":warm_ms,"mesh_build_cpu_ms":baked.build_ms,"mesh_payload_bytes":baked.bytes,"height_source_bytes":16*512*512*4,"memory_static_delta":after-before,"tiles":baked.builds,"plans":baked.plans.size(),"near_vertices":baked.near_vertices,"near_source_error":baked.max_source_error,"clipped_boundary_triangles":baked.clipped_boundary_triangles,"max_tile_area_error":baked.max_tile_area_error}
	print("STOCK_ARCH_PREP ",JSON.stringify(prep))
	var cases: Array[String]=["A_clipmap","B_baked_quadtree","C_clipmap_repeat"]
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var reference: Array[Image]=[]
	var repeat_ok:=true
	var failed: String="" if ready else baked.error
	if test_ci:
		DirAccess.make_dir_recursive_absolute("res://architecture_evidence")
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for kind in cases:
		if not failed.is_empty():
			break
		var use_baked:=kind=="B_baked_quadtree"
		terrain.visible=not use_baked
		baked.root.visible=use_baked
		status.text="Mimari A/B: "+kind
		panel.hide()
		stick.hide()
		for i in range(poses.size()):
			var p:=poses[i]
			_pose(p.x,p.y,p.z)
			if use_baked and not baked.apply(camera.position):
				failed=baked.error
				break
			await _settle()
			var im:=await _image()
			if test_ci:
				im.save_png("res://architecture_evidence/"+kind+"_"+str(i)+".png")
			if kind=="A_clipmap":
				reference.append(im)
			else:
				var d:=_diff(reference[i],im)
				d["case"]=kind
				d["pose"]=i
				visuals.append(d)
				print("STOCK_ARCH_VISUAL ",JSON.stringify(d))
				if kind=="C_clipmap_repeat":
					repeat_ok=repeat_ok and bool(d.get("ok",false))
		panel.show()
		stick.show()
		if not failed.is_empty():
			break
		_pose(280,55,PI)
		if use_baked and not baked.apply(camera.position):
			failed=baked.error
			break
		await _settle()
		for moving in [false,true]:
			var fr: Array[float]=[]
			var gp: Array[float]=[]
			var dr: Array[float]=[]
			var pr: Array[float]=[]
			var ph: Array[float]=[]
			var update: Array[float]=[]
			var miss_before:=baked.misses
			var warm:=Time.get_ticks_usec()
			while Time.get_ticks_usec()-warm<1500000:
				await get_tree().process_frame
			var begin:=Time.get_ticks_usec()
			var last:=begin
			while true:
				await get_tree().process_frame
				var now:=Time.get_ticks_usec()
				var elapsed:=float(now-begin)/1000000.0
				fr.append(float(now-last)/1000.0)
				last=now
				var g:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
				if is_finite(g) and g>0:
					gp.append(g)
				dr.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
				pr.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
				ph.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
				if elapsed>=seconds and fr.size()>=12:
					break
				if moving:
					_pose(280+8*sin(elapsed*.35),55+elapsed*6,PI+.18*sin(elapsed*.45))
					if use_baked:
						var u:=Time.get_ticks_usec()
						if not baked.apply(camera.position):
							failed=baked.error
							break
						update.append(float(Time.get_ticks_usec()-u)/1000.0)
			var mean: float=diagnostic._avg(fr)
			var row: Dictionary={"case":kind,"moving":moving,"fps":1000.0/mean,"mean_ms":mean,"p95_ms":diagnostic._p95(fr),"max_ms":fr.max(),"gpu_ms":diagnostic._avg(gp),"gpu_n":gp.size(),"draws":diagnostic._avg(dr),"primitives":diagnostic._avg(pr),"physics_ms":diagnostic._avg(ph),"mesh_update_ms":diagnostic._avg(update),"mesh_update_max_ms":update.max() if not update.is_empty() else 0.0,"cache_misses":baked.misses-miss_before,"frame_ms":fr}
			# 60 FPS on an empty viewport must never count as a valid result.
			if use_baked and (float(row.primitives)<10000.0 or baked.active.is_empty()):
				failed="insufficient rendered terrain geometry"
			row["valid"]=failed.is_empty()
			rows.append(row)
			print("STOCK_ARCH_CASE ",JSON.stringify(row))
			if not failed.is_empty():
				break
	if is_instance_valid(baked.root):
		baked.root.visible=false
	baked.close()
	terrain.visible=true
	vp.scaling_3d_scale=scale
	_profile_changed(saved_profile)
	terrain.set_meta("stock_native_mode",saved_mode)
	terrain.collision_mode=saved_collision
	camera.global_transform=saved_pose
	yaw=saved_yaw
	pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var complete: bool=ready and failed.is_empty() and rows.size()==6 and visuals.size()==10 and repeat_ok
	var report: Dictionary={"schema":"terrain3d-architecture-v1","complete":complete,"failure":failed,"prep":prep,"cases":rows,"visuals":visuals,"final_boundary_triangles":baked.clipped_boundary_triangles,"final_max_tile_area_error":baked.max_tile_area_error,"baked_visual_equivalence_required_for_shipping":true,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"godot":Engine.get_version_info(),"viewport":[vp.size.x,vp.size.y],"world":fixture,"ci_software":test_ci}
	report_text=JSON.stringify(report)
	var file:=FileAccess.open("user://Terrain3D_architecture.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(report_text)
		file.close()
	for b in buttons:
		b.disabled=false
	copy_button.disabled=file==null
	native_active=false
	status.text="Mimari A/B tamam: %d/6 · JSON kopyala"%rows.size()
	print("STOCK_ARCH_DONE cases=",rows.size()," complete=",complete," saved=",file!=null)
	if test_ci:
		get_tree().quit(0 if complete and file!=null else 1)
