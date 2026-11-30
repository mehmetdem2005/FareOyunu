extends RefCounted
const Guard=preload("res://walk_shader_bounds.gd")
const Light=preload("res://stock_lightweight_benchmark.gdshader")
const MobileProfile=preload("res://addons/terrain_3d/src/mobile_shader_profile.gd")
var host: Node3D
var results: Array[Dictionary]=[]
var active:=false
var ci:=false
var pose:=Transform3D.IDENTITY
var rid:=RID()
func _init(owner: Node3D) -> void:
	host=owner
func _avg(a: Array[float]) -> Variant:
	if a.is_empty():
		return null
	var total:=0.0
	for n in a:
		total+=n
	return total/a.size()
func _p95(a: Array[float]) -> Variant:
	if a.is_empty():
		return null
	var b:=a.duplicate()
	b.sort()
	return b[clampi(ceili(b.size()*.95)-1,0,b.size()-1)]
func run() -> void:
	if active or host.running:
		return
	active=true
	ci=OS.get_environment("STOCK_WALK_DIAG_CI")=="1"
	var t: Terrain3D=host.terrain
	var vp: Viewport=host.get_viewport()
	rid=vp.get_viewport_rid()
	var saved_scale: float=vp.scaling_3d_scale
	var saved_profile: int=host.profile
	var saved_pose: Transform3D=host.camera.global_transform
	var saved_yaw: float=host.yaw
	var saved_pitch: float=host.pitch
	host.stick.reset()
	host.start_button.disabled=true
	host.profile_choice.disabled=true
	host.diagnostic_button.disabled=true
	host.copy_button.disabled=true
	host._spawn()
	pose=host.camera.global_transform
	RenderingServer.viewport_set_measure_render_time(rid,true)
	results.clear()
	var cases: Array[Dictionary]=[
		{"id":"A_full_fast","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"B_full_original_guard","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"original"},
		{"id":"C_lightweight","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"light"},
		{"id":"M_mobile","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"mobile"},
		{"id":"A_repeat","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"D_mesh32_lod8","mesh":32,"lod":8,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"E_mesh16_lod9","mesh":16,"lod":9,"scale":1.0,"visible":true,"collision":1,"shader":"fast"},
		{"id":"F_scale75","mesh":48,"lod":7,"scale":.75,"visible":true,"collision":1,"shader":"fast"},
		{"id":"G_no_terrain","mesh":48,"lod":7,"scale":1.0,"visible":false,"collision":1,"shader":"fast"},
		{"id":"H_no_collision","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":0,"shader":"fast"},
		{"id":"A_final","mesh":48,"lod":7,"scale":1.0,"visible":true,"collision":1,"shader":"fast"}
	]
	var failure: String=""
	for c in cases:
		t.visible=true
		t.mesh_size=int(c.mesh)
		t.mesh_lods=int(c.lod)
		t.collision_mode=int(c.collision)
		vp.scaling_3d_scale=float(c.scale)
		if c.shader=="mobile":
			var m: Dictionary=MobileProfile.apply(t)
			if not m.get("ok",false):
				failure="mobile profile "+str(m)
				break
		elif c.shader=="light":
			if t.data.get_region_count()!=16 or t.region_size!=512 or t.assets.get_texture_count()!=1:
				failure="lightweight fixture mismatch"
				break
			t.material.shader_override_enabled=false
			t.material.shader_override=Light.duplicate()
			t.material.shader_override_enabled=true
			t.material.set_shader_param("auto_base_texture",0)
			t.material.set_shader_param("auto_overlay_texture",0)
			t.material.set_shader_param("macro_variation_enabled",false)
		else:
			var g: Dictionary=Guard.apply(t.material,t.data.get_region_count(),c.shader=="fast")
			if not g.get("ok",false):
				failure="guard failure "+str(g)
				break
		t.visible=bool(c.visible)
		host.camera.global_transform=pose
		host.status.text="Teşhis: "+str(c.id)+" / 11"
		var warm:=Time.get_ticks_usec()
		var n:=0
		while Time.get_ticks_usec()-warm<(1000000 if ci else 2500000) or n<8:
			await host.get_tree().process_frame
			n+=1
		var frame: Array[float]=[]
		var cpu: Array[float]=[]
		var gpu: Array[float]=[]
		var draws: Array[float]=[]
		var prims: Array[float]=[]
		var physics: Array[float]=[]
		var process: Array[float]=[]
		var start:=Time.get_ticks_usec()
		var last:=start
		while Time.get_ticks_usec()-start<(1500000 if ci else 5000000) or frame.size()<8:
			await host.get_tree().process_frame
			var now:=Time.get_ticks_usec()
			frame.append(float(now-last)/1000.0)
			last=now
			var gtime:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
			var ctime:=RenderingServer.viewport_get_measured_render_time_cpu(rid)
			if is_finite(gtime) and gtime>0.0:
				gpu.append(gtime)
			if is_finite(ctime) and ctime>0.0:
				cpu.append(ctime)
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
			process.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000.0)
		var mean: float=float(_avg(frame))
		var row: Dictionary=c.duplicate()
		row.merge({"fps":1000.0/mean,"frame_mean_ms":mean,"frame_p95_ms":_p95(frame),"frame_count":frame.size(),"render_cpu_ms":_avg(cpu),"gpu_ms":_avg(gpu),"gpu_n":gpu.size(),"cpu_n":cpu.size(),"draws_mean":_avg(draws),"primitives_mean":_avg(prims),"physics_ms":_avg(physics),"process_ms":_avg(process),"frame_ms":frame})
		results.append(row)
		print("STOCK_DIAG_CASE ",JSON.stringify(row))
	# Restore exact profile and camera; diagnostic changes are not shipping settings.
	vp.scaling_3d_scale=saved_scale
	host._profile_changed(saved_profile)
	host.camera.global_transform=saved_pose
	host.yaw=saved_yaw
	host.pitch=saved_pitch
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var payload: Dictionary={"schema":"stock-fixed-ab-v1","cases":results,"complete":results.size()==cases.size() and failure.is_empty(),"failure":failure,"device":OS.get_model_name(),"gpu":RenderingServer.get_video_adapter_name(),"godot":Engine.get_version_info(),"viewport":[vp.size.x,vp.size.y],"camera_position":[pose.origin.x,pose.origin.y,pose.origin.z],"world":host.fixture,"ci_software":ci}
	host.report_text=JSON.stringify(payload)
	var path: String="user://Terrain3D_AB_"+str(Time.get_unix_time_from_system()).replace(".","_")+".json"
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file!=null:
		file.store_string(host.report_text)
		file.close()
	host.status.text="Teşhis tamam: "+str(results.size())+"/11 · JSON kopyala"
	host.start_button.disabled=false
	host.profile_choice.disabled=false
	host.diagnostic_button.disabled=false
	host.copy_button.disabled=false
	active=false
	print("STOCK_DIAG_DONE cases=",results.size()," saved=",file!=null," complete=",payload.complete)
	if ci:
		host.get_tree().quit(0 if file!=null and payload.complete else 1)
