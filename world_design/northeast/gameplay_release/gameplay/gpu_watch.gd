extends Node
## Low-frequency CPU-side counters. No GPU readback, fence, screenshot or forced sync.
const LOG_PATH="user://vulkan_watch.jsonl"
const PERIOD:float=5.0
# Android frame budget controller. Keep the HUD at native resolution.
const MIN_SCALE:=0.65
var native_scale:=1.0
var previous_tick:int=0
var window_us:int=0
var window_frames:int=0
var frame_times:=PackedFloat32Array()
var metric_previous:int=0
var gpu_sum:=0.0
var gpu_count:=0
var fast_windows:int=0
var texture_mode:String="raw"
var actor:Node3D
var elapsed:float=0.0
var peak_ms:float=0.0
var frames:int=0
var running:bool=false
var pbr_enabled:bool=true
var occlusion_enabled:bool=false
func set_occlusion_mode(value:bool):
	occlusion_enabled=value
	elapsed=0.0;frames=0;peak_ms=0.0
	if running:sample("occlusion_switch")
func set_pbr_mode(value:bool):
	pbr_enabled=value
	elapsed=0.0;frames=0;peak_ms=0.0
	if running:sample("pbr_switch")
func start(player:Node3D):
	actor=player
	native_scale=get_viewport().scaling_3d_scale
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	var f:=FileAccess.open(LOG_PATH,FileAccess.WRITE)
	if f==null:
		push_warning("GPU_WATCH could not open log")
		return
	f.store_line(JSON.stringify({"event":"start","version":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"time":Time.get_datetime_string_from_system(),"texture_mode":texture_mode,"refresh_hz":safe_refresh_rate(),"vsync_mode":DisplayServer.window_get_vsync_mode(),"fps_cap":Engine.max_fps,"physics_hz":Engine.physics_ticks_per_second,"android_frame_pacing":ProjectSettings.get_setting("display/window/frame_pacing/android/enable_frame_pacing"),"swappy_mode":ProjectSettings.get_setting("display/window/frame_pacing/android/swappy_mode")}))
	f.flush()
	running=true
	print("GPU_WATCH_PATH ",ProjectSettings.globalize_path(LOG_PATH))
	sample("ready")
func _process(dt:float):
	if is_instance_valid(actor) and OS.get_name()=="Android":update_render_scale()
	if not running:return
	var stamp:=Time.get_ticks_usec()
	if metric_previous>0:frame_times.append(float(stamp-metric_previous)/1000.0)
	metric_previous=stamp
	elapsed+=dt;frames+=1;peak_ms=maxf(peak_ms,dt*1000.0)
	if elapsed>=PERIOD:
		sample("interval")
		elapsed=0.0;frames=0;peak_ms=0.0
func update_render_scale():
	var now:=Time.get_ticks_usec()
	var interval:=now-previous_tick
	previous_tick=now
	if interval<=0 or now==interval:
		window_us=0
		window_frames=0
		fast_windows=0
		return
	var viewport:=get_viewport()
	var reading:=RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
	if reading>0.0:
		gpu_sum+=reading
		gpu_count+=1
	window_us+=interval
	window_frames+=1
	if window_us<1000000:return
	var mean_ms:=float(window_us)/window_frames/1000.0
	var gpu_ms:=gpu_sum/maxi(gpu_count,1) if gpu_count*2>=window_frames else 0.0
	gpu_sum=0.0
	gpu_count=0
	window_us=0
	window_frames=0
	var scale_now:=viewport.scaling_3d_scale
	if mean_ms>19.5 and gpu_ms>=15.0:
		viewport.scaling_3d_scale=maxf(native_scale*MIN_SCALE,scale_now-native_scale*.05)
		fast_windows=0
	elif mean_ms<17.5 and gpu_ms<13.0:
		fast_windows+=1
		if fast_windows>=6:
			viewport.scaling_3d_scale=minf(native_scale,scale_now+native_scale*.05)
			fast_windows=0
	else:
		fast_windows=0
func _notification(what:int):
	if what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_APPLICATION_RESUMED:
		metric_previous=0
		frame_times.clear()
		previous_tick=0
		window_us=0
		window_frames=0
		gpu_sum=0.0
		gpu_count=0
		fast_windows=0
	if running and (what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_APPLICATION_FOCUS_OUT):
		sample("focus_loss")
func sample(event:String):
	if not is_instance_valid(actor):return
	var p:Vector3=actor.global_position
	var v:Vector3=actor.get("velocity") if actor is CharacterBody3D else Vector3.ZERO
	var row:Dictionary={"event":event,"pbr_enabled":pbr_enabled,"occlusion_enabled":occlusion_enabled,"ms":Time.get_ticks_msec(),"pos":[p.x,p.y,p.z],"velocity":[v.x,v.y,v.z],"fps":Engine.get_frames_per_second(),"fps_cap":Engine.max_fps,"vsync_mode":DisplayServer.window_get_vsync_mode(),"refresh_hz":safe_refresh_rate(),"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"texture_mode":texture_mode,"frames":frames,"peak_frame_ms":peak_ms,"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer_bytes":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"objects":int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC))}
	var viewport_rid:=get_viewport().get_viewport_rid()
	var gpu_ms:=RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
	if event=="interval" and not frame_times.is_empty():
		frame_times.sort()
		row["frame_p95_ms"]=frame_times[ceili(frame_times.size()*.95)-1]
		row["wall_peak_ms"]=frame_times[-1]
		frame_times.clear()
	row["render_scale"]=get_viewport().scaling_3d_scale
	row["viewport_gpu_ms"]=gpu_ms if gpu_ms>0.0 else null
	row["viewport_render_cpu_ms"]=RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid)
	var f:=FileAccess.open(LOG_PATH,FileAccess.READ_WRITE)
	if f!=null:
		f.seek_end();f.store_line(JSON.stringify(row));f.flush()
	print("GPU_WATCH ",JSON.stringify(row))

func safe_refresh_rate()->float:
	var rate:float=DisplayServer.screen_get_refresh_rate()
	return rate if is_finite(rate) and rate>0.0 else -1.0
