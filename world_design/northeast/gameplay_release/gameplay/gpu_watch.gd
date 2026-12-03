extends Node
## Low-frequency CPU-side counters. No GPU readback, fence, screenshot or forced sync.
const LOG_PATH="user://vulkan_watch.jsonl"
const PERIOD:float=5.0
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
	var f:=FileAccess.open(LOG_PATH,FileAccess.WRITE)
	if f==null:
		push_warning("GPU_WATCH could not open log")
		return
	f.store_line(JSON.stringify({"event":"start","version":Engine.get_version_info(),"adapter":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_method(),"time":Time.get_datetime_string_from_system()}))
	f.flush()
	running=true
	print("GPU_WATCH_PATH ",ProjectSettings.globalize_path(LOG_PATH))
	sample("ready")
func _process(dt:float):
	if not running:return
	elapsed+=dt;frames+=1;peak_ms=maxf(peak_ms,dt*1000.0)
	if elapsed>=PERIOD:
		sample("interval")
		elapsed=0.0;frames=0;peak_ms=0.0
func _notification(what:int):
	if running and (what==NOTIFICATION_APPLICATION_PAUSED or what==NOTIFICATION_APPLICATION_FOCUS_OUT):
		sample("focus_loss")
func sample(event:String):
	if not is_instance_valid(actor):return
	var p:Vector3=actor.global_position
	var v:Vector3=actor.get("velocity") if actor is CharacterBody3D else Vector3.ZERO
	var row:Dictionary={"event":event,"pbr_enabled":pbr_enabled,"occlusion_enabled":occlusion_enabled,"ms":Time.get_ticks_msec(),"pos":[p.x,p.y,p.z],"velocity":[v.x,v.y,v.z],"fps":Engine.get_frames_per_second(),"frames":frames,"peak_frame_ms":peak_ms,"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"buffer_bytes":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"objects":int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC))}
	var f:=FileAccess.open(LOG_PATH,FileAccess.READ_WRITE)
	if f!=null:
		f.seek_end();f.store_line(JSON.stringify(row));f.flush()
	print("GPU_WATCH ",JSON.stringify(row))
