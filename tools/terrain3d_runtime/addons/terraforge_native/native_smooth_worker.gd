@tool
extends RefCounted
## Native static planner gets only a private, value-only snapshot. No terrain handle.
var _thread: Thread
var _discard := false

# Prior maps are read-only while this single-flight worker is alive.
# Duplicate and merge on the worker, never mutate the supplied maps.
static func _compute(snapshot: Dictionary, prior_before: Dictionary, prior_after: Dictionary, limit: int) -> Dictionary:
	var started := Time.get_ticks_usec()
	var method := "tf_plan_basic_snapshot" if bool(snapshot.get("basic",false)) else "tf_plan_smooth_snapshot"
	var result: Variant=ClassDB.class_call_static("Terrain3DData",method,snapshot)
	if not result is Dictionary:
		return {"error":"Smooth static planner unavailable."}
	result["worker_us"]=Time.get_ticks_usec()-started
	if limit>0 and str(result.get("error","invalid")).is_empty() and not prior_after.is_empty():
		var originals: Dictionary=result["originals"]
		var changes: Dictionary=result["changes"]
		# Only prepare where the upper bound proves the existing segment fits.
		# Exact-overlap/capacity cases keep the established main-thread path.
		if not changes.is_empty() and prior_before.size()+originals.size()<=limit:
			var history_started := Time.get_ticks_usec()
			var merged_before := prior_before.duplicate()
			var merged_after := prior_after.duplicate()
			merged_before.merge(originals,false)
			merged_after.merge(changes,true)
			result["prepared_before"]=merged_before
			result["prepared_after"]=merged_after
			result["prior_before"]=prior_before
			result["prior_after"]=prior_after
			result["history_worker_us"]=Time.get_ticks_usec()-history_started
	return result

func busy() -> bool:
	return _thread!=null

func start(snapshot: Dictionary, prior_before: Dictionary = {}, prior_after: Dictionary = {}, limit: int = 0) -> Error:
	if busy():
		return ERR_BUSY
	_discard=false
	_thread=Thread.new()
	# Deep duplicate dictionary; packed array explicitly duplicated.
	var copy := snapshot.duplicate(true)
	var samples: PackedFloat32Array=snapshot["samples"]
	copy["samples"]=samples.duplicate()
	var error := _thread.start(_compute.bind(copy,prior_before,prior_after,limit))
	if error!=OK:
		_thread=null
	return error

func cancel() -> void:
	_discard=true

func poll() -> Dictionary:
	if not busy() or _thread.is_alive():
		return {}
	var result: Variant=_thread.wait_to_finish()
	_thread=null
	if _discard:
		return {"error":"Yumuşatma iptal edildi."}
	if not result is Dictionary:
		return {"error":"Smooth worker returned invalid result."}
	return result

func shutdown() -> void:
	if busy():
		_discard=true
		_thread.wait_to_finish()
		_thread=null
