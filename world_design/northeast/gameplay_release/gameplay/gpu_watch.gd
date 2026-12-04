extends Node
## Low-frequency CPU-side counters. No GPU readback, fence, screenshot or forced sync.
const PERIOD:float=1.0
const BATCH_SECONDS:float=5.0
const MAX_SAMPLES:int=60
class ErrorSink:
	extends Logger
	var lock:=Mutex.new()
	var rows:Dictionary={}
	var total:int=0
	var omitted:int=0
	func _log_error(function:String,file:String,line:int,code:String,rationale:String,_editor_notify:bool,error_type:int,_script_backtraces:Array[ScriptBacktrace])->void:
		lock.lock()
		total+=1
		var key:String="%s:%d:%d:%s"%[file,line,error_type,code.substr(0,256)]
		if rows.has(key):
			rows[key]["count"]+=1
		elif rows.size()<128:
			rows[key]={"file":file,"line":line,"function":function,"type":error_type,"code":code.substr(0,512),"rationale":rationale.substr(0,512),"count":1}
		else:
			omitted+=1
		lock.unlock()
	func drain()->Dictionary:
		lock.lock()
		var result:Dictionary={"total":total,"unclassified":omitted,"groups":rows.values()}
		rows={};total=0;omitted=0
		lock.unlock()
		return result
var sink:=ErrorSink.new()
var world_ref:Node
var session_id:String=""
var report_dir:String=""
var fallback_dir:String=""
var status_text:String="JSON: bekliyor"
var metadata:Dictionary={}
var batch:Array[Dictionary]=[]
var batch_elapsed:float=0.0
var sequence:int=0
var writer_id:int=-1
var writer_result:Dictionary={}
var dropped_samples:int=0
func _ready():
	OS.add_logger(sink)
func initialize_report_path():
	session_id=Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_usec())
	fallback_dir=ProjectSettings.globalize_path("user://FareOyunu/"+session_id)
	DirAccess.make_dir_recursive_absolute(fallback_dir)
	var downloads:=OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS,true)
	report_dir=downloads.path_join("FareOyunu").path_join(session_id) if OS.get_name()=="Android" and not downloads.is_empty() else fallback_dir
	if DirAccess.make_dir_recursive_absolute(report_dir)!=OK:report_dir=fallback_dir
	status_text="JSON: Download" if report_dir!=fallback_dir else "JSON: user://"
	print("FARE_REPORT_PATH ",report_dir)
func poll_writer():
	if writer_id==-1 or not WorkerThreadPool.is_task_completed(writer_id):return
	WorkerThreadPool.wait_for_task_completion(writer_id)
	writer_id=-1
	if writer_result.get("failed",false):
		status_text="JSON: yazma hatasi"
	elif writer_result.get("fallback",false):
		report_dir=fallback_dir
		status_text="JSON: user:// (izin)"
	writer_result={}
func flush_batch():
	if writer_id!=-1 or batch.is_empty():return
	sequence+=1
	var packet:Dictionary={"schema":2,"session":session_id,"segment":sequence,"metadata":metadata,"dropped_samples":dropped_samples,"samples":batch,"errors":sink.drain()}
	batch=[];dropped_samples=0;batch_elapsed=0.0
	writer_result={}
	writer_id=WorkerThreadPool.add_task(write_batch.bind(packet,report_dir,fallback_dir,writer_result))
static func write_json(path:String,value:Dictionary)->bool:
	var temp:=path+".tmp"
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if f==null:return false
	f.store_string(JSON.stringify(value))
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	if not ok:return false
	return DirAccess.rename_absolute(temp,path)==OK
static func write_batch(packet:Dictionary,target:String,fallback:String,result:Dictionary):
	var categories:Dictionary={"frames":[],"render":[],"systems":[],"movement":[],"errors":packet.errors}
	for sample_row:Dictionary in packet.samples:
		for category:String in ["frames","render","systems","movement"]:
			categories[category].append({"ms":sample_row.ms,"event":sample_row.event,"data":sample_row[category]})
	for category:String in categories:
		var filename:="%06d_%s.json"%[packet.segment,category]
		var payload:Dictionary={"schema":packet.schema,"session":packet.session,"segment":packet.segment,"category":category,"metadata":packet.metadata,"dropped_samples":packet.dropped_samples,"data":categories[category]}
		if write_json(target.path_join(filename),payload):continue
		result["fallback"]=true
		if target==fallback or not write_json(fallback.path_join(filename),payload):result["failed"]=true
func finish_writer():
	if writer_id!=-1:
		WorkerThreadPool.wait_for_task_completion(writer_id)
		writer_id=-1
		if writer_result.get("fallback",false):report_dir=fallback_dir
	if not batch.is_empty():
		flush_batch()
		if writer_id!=-1:
			WorkerThreadPool.wait_for_task_completion(writer_id)
			writer_id=-1
func _exit_tree():
	if running and is_instance_valid(actor):sample("exit")
	finish_writer()
	OS.remove_logger(sink)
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
	initialize_report_path()
	metadata={"version":Engine.get_version_info(),"os":OS.get_name(),"cpu":OS.get_processor_name(),"cpu_count":OS.get_processor_count(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"texture_mode":texture_mode,"measurement_note":"GPU readings may be delayed/repeated; zero means unavailable; no hardware CPU utilization, GPU utilization or temperatures inferred; diagnostic overhead included"}
	running=true
	sample("ready")
func _process(dt:float):
	if is_instance_valid(actor) and OS.get_name()=="Android":update_render_scale()
	if not running:return
	poll_writer()
	batch_elapsed+=dt
	var stamp:=Time.get_ticks_usec()
	if metric_previous>0 and frame_times.size()<4096:frame_times.append(float(stamp-metric_previous)/1000.0)
	metric_previous=stamp
	elapsed+=dt;frames+=1;peak_ms=maxf(peak_ms,dt*1000.0)
	if elapsed>=PERIOD:
		sample("interval")
		elapsed=0.0;frames=0;peak_ms=0.0
	if batch_elapsed>=BATCH_SECONDS:flush_batch()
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
		finish_writer()
func sample(event:String):
	if not is_instance_valid(actor):return
	var p:Vector3=actor.global_position
	var v:Vector3=actor.get("velocity") if actor is CharacterBody3D else Vector3.ZERO
	var row:Dictionary={"event":event,"pbr_enabled":pbr_enabled,"occlusion_enabled":occlusion_enabled,"ms":Time.get_ticks_msec(),"pos":[p.x,p.y,p.z],"velocity":[v.x,v.y,v.z],"fps":Engine.get_frames_per_second(),"fps_cap":Engine.max_fps,"vsync_mode":DisplayServer.window_get_vsync_mode(),"refresh_hz":safe_refresh_rate(),"physics_ms":Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0,"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.0,"texture_mode":texture_mode,"frames":frames,"peak_frame_ms":peak_ms,"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer_bytes":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"objects":int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC))}
	var viewport_rid:=get_viewport().get_viewport_rid()
	var gpu_ms:=RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid)
	var raw_frames:Array=Array(frame_times)
	var sorted:=frame_times.duplicate()
	sorted.sort()
	var frame:Dictionary={"fps":row.fps,"fps_cap":row.fps_cap,"vsync_mode":row.vsync_mode,"refresh_hz":row.refresh_hz,"frames":frames,"frame_ms":raw_frames,"physics_ms":row.physics_ms,"process_ms":row.process_ms}
	if not sorted.is_empty():
		frame["p50_ms"]=sorted[ceili(sorted.size()*.50)-1]
		frame["p95_ms"]=sorted[ceili(sorted.size()*.95)-1]
		frame["p99_ms"]=sorted[ceili(sorted.size()*.99)-1]
		frame["max_ms"]=sorted[-1]
		frame["over_16_67_ms"]=0;frame["over_33_33_ms"]=0
		for ms:float in sorted:
			if ms>16.667:frame["over_16_67_ms"]+=1
			if ms>33.333:frame["over_33_33_ms"]+=1
	frame_times.clear()
	var render:Dictionary={"viewport_gpu_ms":gpu_ms if gpu_ms>0.0 else null,"viewport_render_cpu_ms":RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid),"render_scale":get_viewport().scaling_3d_scale,"viewport":[get_viewport().get_visible_rect().size.x,get_viewport().get_visible_rect().size.y],"draw_calls":row.draw_calls,"primitives":row.primitives,"objects":row.objects,"video_bytes":row.video_bytes,"texture_bytes":row.texture_bytes,"buffer_bytes":row.buffer_bytes,"pbr_enabled":pbr_enabled,"occlusion_enabled":occlusion_enabled}
	var systems:Dictionary={"static_bytes":row.static_bytes,"os_memory":OS.get_memory_info(),"monitor_values_by_enum_index":[]}
	for index in range(Performance.MONITOR_MAX):
		systems.monitor_values_by_enum_index.append(Performance.get_monitor(index as Performance.Monitor))
	if is_instance_valid(world_ref) and world_ref.has_method("diagnostic_world"):systems["world"]=world_ref.diagnostic_world()
	var movement:Dictionary={"position":row.pos,"velocity":row.velocity}
	if actor.has_method("diagnostic_motion"):movement.merge(actor.diagnostic_motion())
	if batch.size()>=MAX_SAMPLES:
		batch.pop_front();dropped_samples+=1
	batch.append({"event":event,"ms":row.ms,"frames":frame,"render":render,"systems":systems,"movement":movement})

func safe_refresh_rate()->float:
	var rate:float=DisplayServer.screen_get_refresh_rate()
	return rate if is_finite(rate) and rate>0.0 else -1.0
