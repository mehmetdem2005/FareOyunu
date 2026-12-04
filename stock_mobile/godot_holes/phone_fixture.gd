extends Node3D
# Standalone on-device A/B fixture: no game assets or existing project changes.
class Counter extends Logger:
	var mutex:=Mutex.new()
	var warnings:int=0
	func _log_error(_function:String,_file:String,_line:int,code:String,rationale:String,_editor_notify:bool,_error_type:int,_script_backtraces:Array[ScriptBacktrace])->void:
		if (code+" "+rationale).contains("Vector3 cannot be normalized"):
			mutex.lock()
			warnings+=1
			mutex.unlock()
	func count()->int:
		mutex.lock()
		var result:=warnings
		mutex.unlock()
		return result
var logger:=Counter.new()
var logger_ok:bool=false
var report:=""
var status:Label
var copy_button:Button
var ground:StaticBody3D
var door:StaticBody3D
var field:HeightMapShape3D
var heights:=PackedFloat32Array()
func _ready():
	OS.add_logger(logger)
	var before:=logger.count()
	push_warning("Vector3 cannot be normalized — logger self-test only")
	logger_ok=logger.count()==before+1
	var layer:=CanvasLayer.new()
	add_child(layer)
	var panel:=VBoxContainer.new()
	layer.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_constant_override("separation",16)
	status=Label.new()
	status.text="Fizik testi çalışıyor..."
	status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size",24)
	panel.add_child(status)
	copy_button=Button.new()
	copy_button.text="Raporu kopyala"
	copy_button.disabled=true
	copy_button.custom_minimum_size=Vector2(0,64)
	panel.add_child(copy_button)
	copy_button.pressed.connect(func():DisplayServer.clipboard_set(report);copy_button.text="Kopyalandı")
	call_deferred("run")
func run():
	var n:=33
	heights.resize(n*n)
	var rng:=RandomNumberGenerator.new()
	rng.seed=57120
	for i in range(heights.size()):heights[i]=rng.randf_range(-.25,.25)
	field=HeightMapShape3D.new()
	field.map_width=n
	field.map_depth=n
	field.map_data=heights
	ground=StaticBody3D.new()
	var col:=CollisionShape3D.new()
	col.shape=field
	ground.add_child(col)
	add_child(ground)
	door=StaticBody3D.new()
	var dc:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.8,.3,.8)
	dc.shape=box
	door.add_child(dc)
	door.position=Vector3(2.1,.8,2.2)
	add_child(door)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var clean_before:=logger.count()
	var clean:=grid()
	var clean_warnings:=logger.count()-clean_before
	heights[16*n+16]=NAN
	field.map_data=heights
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hole_before:=logger.count()
	var initial:=grid()
	door.position.x=6.1
	await get_tree().physics_frame
	await get_tree().physics_frame
	var moved:=grid()
	var hole_warnings:=logger.count()-hole_before
	heights[16*n+16]=0
	field.map_data=heights
	await get_tree().physics_frame
	await get_tree().physics_frame
	var restored:=grid()
	heights[16*n+16]=NAN
	field.map_data=heights
	await get_tree().physics_frame
	await get_tree().physics_frame
	var reopened:=grid()
	var variant:=str(ProjectSettings.get_setting("application/config/name"))
	var data:Dictionary={"variant":variant,"engine":Engine.get_version_info(),"device":OS.get_model_name(),"renderer":RenderingServer.get_current_rendering_method(),"clean_hits":clean,"hole_hits":initial,"moved_hits":moved,"restored_hits":restored,"reopened_hits":reopened,"clean_warnings":clean_warnings,"hole_warnings":hole_warnings,"geometry_pass":clean==256 and initial==244 and moved==244 and restored==256 and reopened==244,"logger_tested":logger_ok}
	report=JSON.stringify(data)
	status.text=variant+"\n\n"+report
	copy_button.disabled=false
	print("FARE_ANDROID_HOLE_REPORT ",report)
	if "ci_fixture" in OS.get_cmdline_user_args():
		get_tree().quit(0 if data.geometry_pass and logger_ok and clean_warnings==0 and hole_warnings>0 else 1)
func grid()->int:
	var space:=ground.get_world_3d().direct_space_state
	var hits:int=0
	for z in range(-4,4):
		for x in range(-4,4):
			for u:float in [.17,.36,.71,.83]:
				var p:=Vector3(x+u,3,z+.37)
				var q:=PhysicsRayQueryParameters3D.create(p,Vector3(p.x,-3,p.z),1)
				if not space.intersect_ray(q).is_empty():hits+=1
	return hits
