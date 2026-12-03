extends RefCounted
## Diagnostic-only: never changes the shipped profile or selects a winner.
const WAYPOINTS := [Vector3(280,55,180),Vector3(274,69,160),Vector3(279,83,150),Vector3(286,105,210),Vector3(292,130,265),Vector3(305,115,325),Vector3(295,98,365),Vector3(280,78,430)]
# All six permutations: each tier occupies each slot twice, every ordered pair equally often.
const ORDERS := [["off","32","64"],["64","32","off"],["32","64","off"],["off","64","32"],["64","off","32"],["32","off","64"]]
const DEVICE_FRAMES := 150
const DEVICE_WARMUP_S := 1.5
const SENTINEL_FRAMES := 60
const DRIFT_LIMIT_PCT := 5.0

# Android's scoped filesystem bridge cannot reliably read Linux sysfs.
# Do not enumerate or open pseudo-files; reference drift is the only stability gate.
static func telemetry() -> Dictionary:
	return {"thermal_raw":{},"cpu_frequency_khz_reported":{},"gpu_frequency_raw":{},"thermal_access":false,"thermal_state_verified":false,"reason":"sysfs_disabled_unreliable_on_android"}

static func drift_pct(a: float,b: float) -> float:
	if a<=0.0 or b<=0.0: return INF
	return 100.0*absf(b-a)/a

static func stable_reference(anchor: float, before: float, after: float) -> bool:
	return drift_pct(anchor,before)<=DRIFT_LIMIT_PCT and drift_pct(anchor,after)<=DRIFT_LIMIT_PCT and drift_pct(before,after)<=DRIFT_LIMIT_PCT

# Identical reference route outside candidate timing. No counters or readbacks.
static func sentinel(s: Node, quick: bool) -> Dictionary:
	configure(s,"off")
	pose(s,0.0)
	for j in range(8):
		if interrupted(s): break
		await RenderingServer.frame_post_draw
	var values: Array[float]=[]
	var count:=12 if quick else SENTINEL_FRAMES
	var last:=Time.get_ticks_usec()
	for j in range(count):
		if interrupted(s): break
		pose(s,float(j)/float(count-1))
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		values.append(float(now-last)/1000.0)
		last=now
	return {"frame":stats(values),"telemetry":telemetry(),"valid":values.size()==count and not interrupted(s)}

static func pose(s: Node, f: float) -> void:
	var t:=f*float(WAYPOINTS.size()-1)
	var i:=mini(floori(t),WAYPOINTS.size()-2)
	var p: Vector3=WAYPOINTS[i].lerp(WAYPOINTS[i+1],t-i)
	s._pose(p.x,p.y,deg_to_rad(p.z))
	s.camera.rotation.x=-0.16-0.11*sin(f*TAU)

static func configure(s: Node, tier: String) -> void:
	if tier!="off":
		RenderingServer.viewport_set_occlusion_rays_per_thread(int(tier))
	s.view_budget.set_occlusion_enabled(tier!="off")

static func settings(s: Node) -> Dictionary:
	var vp:=s.get_viewport()
	var sun:=s.get_node("Sun") as DirectionalLight3D
	return {"pacing":s._p_pacing(),"viewport":[vp.size.x,vp.size.y],"scale":vp.scaling_3d_scale,
		"renderer":RenderingServer.get_current_rendering_method(),"mesh_size":s.terrain.mesh_size,
		"mesh_lods":s.terrain.mesh_lods,"collision_mode":s.terrain.collision_mode,
		"fov":s.camera.fov,"far":s.camera.far,"near":s.camera.near,
		"shader":s.grass_shader.code.sha256_text(),"exact":s.exact_applied,"bounds":s.bounds_enabled,
		"shadows":sun.shadow_enabled,"zones":s.view_budget.only_inside_occlusion_zones,
		"occluder_valid":s.view_budget.has_valid_terrain_occluder()}

static func interrupted(s: Node) -> bool:
	return s.p_interrupted or not s.p_size_events.is_empty()

static func stats(values: Array[float]) -> Dictionary:
	if values.is_empty(): return {"n":0}
	var sorted:=values.duplicate()
	sorted.sort()
	var total:=0.0
	for v in values: total+=v
	return {"n":values.size(),"mean_ms":total/values.size(),"p50_ms":quantile(sorted,.5),"p95_ms":quantile(sorted,.95),"p99_ms":quantile(sorted,.99),"max_ms":sorted[-1]}

static func quantile(sorted: Array[float], q: float) -> float:
	var index:=float(sorted.size()-1)*q
	return lerpf(sorted[floori(index)],sorted[ceili(index)],index-floorf(index))

static func positive(a: Array[float], v: float) -> void:
	if is_finite(v) and v>0.0: a.append(v)

static func trial(s: Node, tier: String, round_id: int, slot: int, quick: bool, diagnostic: bool=false, probe_count: int=0) -> Dictionary:
	configure(s,tier)
	var count:=probe_count if probe_count>0 else (30 if quick else DEVICE_FRAMES)
	var warm_count:=12 if quick else 60
	var warm_target:=0.5 if quick else DEVICE_WARMUP_S
	var rid:=s.get_viewport().get_viewport_rid()
	var before:=settings(s)
	var sensors_before:=telemetry()
	RenderingServer.viewport_set_measure_render_time(rid,diagnostic)
	# First settle at route start for a minimum elapsed duration; then traverse an
	# identical untimed route for every tier (same spatial workload, not same FPS).
	pose(s,0.0)
	var warm_start:=Time.get_ticks_usec()
	while float(Time.get_ticks_usec()-warm_start)/1000000.0<warm_target and not interrupted(s):
		await RenderingServer.frame_post_draw
	for j in range(warm_count):
		if interrupted(s): break
		pose(s,float(j)/float(warm_count-1))
		await RenderingServer.frame_post_draw
	pose(s,0.0)
	await RenderingServer.frame_post_draw
	var warm_elapsed:=float(Time.get_ticks_usec()-warm_start)/1000000.0
	var wall: Array[float]=[]
	var gpu: Array[float]=[]
	var cpu: Array[float]=[]
	var physics: Array[float]=[]
	var visible_tris: Array[int]=[]
	var active_frames:=0
	var last:=Time.get_ticks_usec()
	for j in range(count):
		if interrupted(s): break
		pose(s,float(j)/float(count-1))
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		wall.append(float(now-last)/1000.0)
		last=now
		# Separate diagnostic pass: never charge counter reads to the primary timing.
		if diagnostic:
			positive(gpu,RenderingServer.viewport_get_measured_render_time_gpu(rid))
			positive(cpu,RenderingServer.viewport_get_measured_render_time_cpu(rid))
			var ph:=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
			if is_finite(ph) and ph>=0.0: physics.append(ph)
			visible_tris.append(RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		if s.get_viewport().use_occlusion_culling: active_frames+=1
	var after:=settings(s)
	return {"tier":tier,"round":round_id,"slot":slot,"warmup_elapsed_s":warm_elapsed,"sample_elapsed_s":0.0 if wall.is_empty() else float(stats(wall).mean_ms)*wall.size()/1000.0,"frame_ms":wall,
		"gpu_reads_ms":gpu,"cpu_render_reads_ms":cpu,"physics_reads_ms":physics,"visible_triangles":visible_tris,
		"frame":stats(wall),"gpu_reported":stats(gpu),"cpu_render_reported":stats(cpu),"physics_reported":stats(physics),
		"occlusion_active_frames":active_frames,"settings_before":before,"settings_after":after,
		"interrupted":interrupted(s),"gpu_capture_freshness_verified":false,"diagnostic_only":diagnostic,"physics_reads_are_independent":false,"telemetry_before":sensors_before,"telemetry_after":telemetry()}

static func compare(rows: Array[Dictionary], tier: String, allowed: bool) -> Dictionary:
	var a: Array[float]=[]
	var b: Array[float]=[]
	var tails_a: Array[float]=[]
	var tails_b: Array[float]=[]
	var pairs: Array[float]=[]
	for round_id in range(ORDERS.size()):
		var ar: Dictionary={}
		var br: Dictionary={}
		for row in rows:
			if row.round!=round_id or row.frame.n==0: continue
			if row.tier=="off": ar=row
			if row.tier==tier: br=row
		if ar.is_empty() or br.is_empty(): continue
		a.append(ar.frame.mean_ms)
		b.append(br.frame.mean_ms)
		tails_a.append(ar.frame.p95_ms)
		tails_b.append(br.frame.p95_ms)
		pairs.append(100.0*(a[-1]-b[-1])/a[-1])
	if a.size()!=ORDERS.size(): return {"tier":tier,"verdict":"incomplete"}
	var am: float=stats(a).mean_ms
	var bm: float=stats(b).mean_ms
	var gain:=100.0*(am-bm)/am
	var noise:=100.0*maxf((float(a.max())-float(a.min()))/am,(float(b.max())-float(b.min()))/bm)
	var guard:=maxf(3.0,noise)
	var verdict:="inconclusive"
	if allowed and gain>guard and float(pairs.min())>0.0 and float(stats(tails_b).mean_ms)<=float(stats(tails_a).mean_ms): verdict="candidate_improvement"
	elif allowed and gain < -guard and float(pairs.max())<0.0: verdict="candidate_regression"
	return {"tier":tier,"off_mean_ms":am,"tier_mean_ms":bm,"gain_pct":gain,"noise_spread_pct":noise,"guard_pct":guard,"paired_gain_pct":pairs,"verdict":verdict}

static func overhead_report(probes: Array[Dictionary]) -> Dictionary:
	if probes.size()<4: return {"available":false,"reason":"not run or incomplete"}
	for i in range(4):
		var row:=probes[i]
		if row.tier!="off" or row.diagnostic_only!=(i==1 or i==2) or row.frame.n!=60 or row.interrupted or row.settings_before!=row.settings_after:
			return {"available":false,"reason":"invalid overhead probe"}
	var a: float=probes[0].frame.mean_ms
	var b: float=probes[1].frame.mean_ms
	var c: float=probes[2].frame.mean_ms
	var d: float=probes[3].frame.mean_ms
	if minf(minf(a,b),minf(c,d))<=0.0: return {"available":false,"reason":"nonpositive timing"}
	var baseline: float=(a+d)/2.0
	var instrumented: float=(b+c)/2.0
	return {"available":true,"baseline_ms":baseline,"instrumented_ms":instrumented,"observed_delta_pct":100.0*(instrumented-baseline)/baseline,"baseline_drift_pct":drift_pct(a,d),"instrumented_repeat_drift_pct":drift_pct(b,c),"reference_stable":drift_pct(a,d)<=DRIFT_LIMIT_PCT and drift_pct(b,c)<=DRIFT_LIMIT_PCT,"causal_cost_verified":false}

static func is_software(adapter: String) -> bool:
	for marker in ["llvmpipe","lavapipe","swiftshader","software","softpipe"]:
		if adapter.to_lower().contains(marker): return true
	return false

static func run(s: Node, quick: bool=false) -> Dictionary:
	var failure: Array[String]=[]
	if not is_instance_valid(s.view_budget) or not s.exact_applied or not s.bounds_enabled:
		return {"schema":"terrain3d-route-benchmark-v3","complete":false,"failure":["P18 resource/profile guard"],"automatic_release_approval":false}
	var vp:=s.get_viewport()
	var rid:=vp.get_viewport_rid()
	var saved_pose: Transform3D=s.camera.global_transform
	var saved_occ: bool=s.view_budget.occlusion_requested
	# Default gameplay is off. Prepare lazily only when the optional test is requested.
	# Restore the user's setting even if the baked resource is invalid.
	s.view_budget.set_occlusion_enabled(true)
	var occluder_valid: bool=s.view_budget.has_valid_terrain_occluder()
	s.view_budget.set_occlusion_enabled(saved_occ)
	if not occluder_valid:
		return {"schema":"terrain3d-route-benchmark-v3","complete":false,"failure":["P18 occluder invalid"],"automatic_release_approval":false}
	# Godot exposes a setter, not a getter; this packaged project owns this setting.
	var saved_rays:=int(ProjectSettings.get_setting("rendering/occlusion_culling/occlusion_rays_per_thread",32))
	var saved_panel: bool=s.p_menu.visible
	var saved_stick: bool=s.stick.visible
	s.native_active=true
	s.p_running=true
	s.p_interrupted=false
	s.p_size_events.clear()
	s.stick.reset()
	s.p_menu.hide()
	s.stick.hide()
	RenderingServer.viewport_set_measure_render_time(rid,false)
	var adapter:=RenderingServer.get_video_adapter_name()
	var software:=is_software(adapter)
	var progress_layer:=CanvasLayer.new()
	s.add_child(progress_layer)
	var progress:=Label.new()
	progress.position=Vector2(12,12)
	progress.add_theme_font_size_override("font_size",24)
	progress_layer.add_child(progress)
	progress.hide()
	var anchor:=settings(s)
	var rows: Array[Dictionary]=[]
	var visuals: Array[Dictionary]=[]
	var reference_checks: Array[Dictionary]=[]
	var diagnostics: Array[Dictionary]=[]
	var drift_detected:=false
	var reference_anchor:=0.0
	# Equal work at every tier, including first-use shader/occlusion preconditioning.
	for tier in ["off","32","64"]:
		configure(s,tier)
		for j in range(12):
			if interrupted(s): break
			pose(s,float(j)/11.0)
			await RenderingServer.frame_post_draw
	# Original four static parity poses, separate from measured frames.
	for p in [0,1,5,6]:
		if interrupted(s): break
		s._o_pose(p)
		var reference: Image
		for tier in ["off","32","64"]:
			configure(s,tier)
			for j in range(10): await RenderingServer.frame_post_draw
			var image:=vp.get_texture().get_image()
			await RenderingServer.frame_post_draw
			var next:=vp.get_texture().get_image()
			var stable:=image.get_data()==next.get_data()
			if tier=="off": reference=image
			var equal:=image.get_size()==reference.get_size() and image.get_data()==reference.get_data()
			visuals.append({"pose":p,"tier":tier,"stable":stable,"exact":equal})
			if not stable or not equal: failure.append("visual parity failed: %d/%s"%[p,tier])
	if not interrupted(s) and failure.is_empty():
		for round_id in range(ORDERS.size()):
			var ref_before:=await sentinel(s,quick)
			if not ref_before.valid:
				failure.append("reference interrupted")
				break
			var before_ms: float=ref_before.frame.mean_ms
			if round_id==0: reference_anchor=before_ms
			if not quick and drift_pct(reference_anchor,before_ms)>DRIFT_LIMIT_PCT:
				reference_checks.append({"round":round_id,"before":ref_before,"accepted":false,"reason":"pre-round drift"})
				drift_detected=true
				break
			for slot in range(3):
				if interrupted(s): break
				var tier: String=ORDERS[round_id][slot]
				print("P16_ROUTE_PROGRESS ",rows.size()+1,"/18 ",tier)
				progress.text="Örtülme testi %d/18 · %s"%[rows.size()+1,tier]
				progress.show()
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				progress.hide()
				var row:=await trial(s,tier,round_id,slot,quick)
				rows.append(row)
				if row.settings_before!=anchor or row.settings_after!=anchor: failure.append("settings drift")
				if row.frame.n!=(30 if quick else DEVICE_FRAMES) or row.interrupted or row.warmup_elapsed_s<(0.5 if quick else DEVICE_WARMUP_S) or row.frame.mean_ms<=0.0: failure.append("incomplete trial")
				if (tier=="off" and row.occlusion_active_frames!=0) or (tier!="off" and row.occlusion_active_frames!=row.frame.n): failure.append("occlusion did not exercise requested mode")
				if not failure.is_empty(): break
			if interrupted(s) or not failure.is_empty(): break
			var ref_after:=await sentinel(s,quick)
			if not ref_after.valid:
				failure.append("reference interrupted")
				break
			var stable:=stable_reference(reference_anchor,before_ms,float(ref_after.frame.mean_ms))
			reference_checks.append({"round":round_id,"before":ref_before,"after":ref_after,"accepted":stable,"anchor_drift_pct":drift_pct(reference_anchor,float(ref_after.frame.mean_ms))})
			if not quick and not stable:
				drift_detected=true
				break
	# ABBA overhead observation at the same tier. Separate from primary results.
	# Counter freshness and GPU availability remain explicitly unverified.
	if not quick and not drift_detected and failure.is_empty() and not interrupted(s) and rows.size()==18:
		for enabled in [false,true,true,false]:
			if interrupted(s): break
			var probe:=await trial(s,"off",-1,diagnostics.size(),false,enabled,60)
			diagnostics.append(probe)
		RenderingServer.viewport_set_measure_render_time(rid,false)
		for tier in ["32","64"]:
			if interrupted(s): break
			diagnostics.append(await trial(s,tier,-1,diagnostics.size(),false,true,60))
		RenderingServer.viewport_set_measure_render_time(rid,false)
	if drift_detected: failure.append("reference drift > 5%; stop and cool device before a new session")
	if interrupted(s): failure.append("focus lost or viewport resized")
	if settings(s)!=anchor: failure.append("final settings drift")
	var complete:=failure.is_empty() and rows.size()==18 and visuals.size()==12
	# Capped wall times can describe observed frame pacing, not uncapped headroom.
	var eligible:=false # Thermal state, GPU freshness and compositor headroom are not verified.
	var observed_eligible:=complete and not quick and not software and not drift_detected
	var comparisons: Array[Dictionary]=[compare(rows,"32",false),compare(rows,"64",false)]
	var result:={"schema":"terrain3d-route-benchmark-v3","complete":complete,"failure":failure,"quick":quick,
		"adapter":adapter,"os":OS.get_name(),"device":OS.get_model_name(),"engine":Engine.get_version_info(),"software_detected":software,
		"settings":anchor,"orders":ORDERS,"rows":rows,"visuals":visuals,"comparisons":comparisons,
		"reference_checks":reference_checks,"reference_drift_detected":drift_detected,"reference_limit_pct":DRIFT_LIMIT_PCT,"observed_comparison_eligible":observed_eligible,"diagnostic_rows":diagnostics,"instrumentation_overhead":overhead_report(diagnostics),
		"automatic_release_approval":false,"gpu_capture_freshness_verified":false,"performance_candidate_eligible":eligible,
		"note":"Primary: fixed spatial samples, no render timing counters; reference drift gate is not a thermal sensor. Diagnostic counters are separate and may be stale. Thermal state and Android compositor headroom are not verified. No automatic winner."}
	RenderingServer.viewport_set_measure_render_time(rid,false)
	progress_layer.queue_free()
	s.camera.global_transform=saved_pose
	RenderingServer.viewport_set_occlusion_rays_per_thread(saved_rays)
	s.view_budget.set_occlusion_enabled(saved_occ)
	s.p_menu.visible=saved_panel
	s.stick.visible=saved_stick
	s.p_running=false
	s.native_active=false
	s._refresh_view_button()
	return result
