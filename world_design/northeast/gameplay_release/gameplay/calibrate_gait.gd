extends SceneTree
func _initialize():call_deferred("run")
func run():
	var d=GLTFDocument.new();var s=GLTFState.new();assert(d.append_from_file("res://gameplay/assets/mouse_r39_corrected.glb",s)==OK)
	var a=d.generate_scene(s);root.add_child(a);a.rotation.y=PI
	var rig:Skeleton3D=a.find_children("*","Skeleton3D",true,false)[0]
	var anim:AnimationPlayer=a.find_children("*","AnimationPlayer",true,false)[0]
	anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.play("MouseRig")
	var clip:Animation=anim.get_animation("MouseRig")
	preload("res://gameplay/gait_retarget.gd").apply(clip)
	var length:float=clip.length
	print("CLIPS ",anim.get_animation_list()," length ",length)
	var result:Array=[]
	for i in range(241):
		anim.seek(length*float(i)/240.0,true);rig.force_update_all_bone_transforms()
		var row:Array=[]
		for name in ["toes.L","toes.R","front_toes.L","front_toes.R"]:
			var p:Transform3D=rig.global_transform*rig.get_bone_global_pose(rig.find_bone(name))
			var v:Vector3=p.origin+p.basis.y*(.065 if row.size()<2 else .035)-Vector3.UP*.009
			row.append([v.x,v.y,v.z])
		result.append(row)
	var f=FileAccess.open("/tmp/gait_v56_samples.json",FileAccess.WRITE);f.store_string(JSON.stringify({"length":length,"samples":result}));f.close()
	a.queue_free();await process_frame;quit()
