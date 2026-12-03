extends SceneTree
const G=preload("res://gameplay/gait_clock.gd")
func _initialize():call_deferred("run")
func run():
	var d:=GLTFDocument.new();var s:=GLTFState.new();assert(d.append_from_file("res://gameplay/assets/mouse_r39_corrected.glb",s)==OK)
	var a=d.generate_scene(s);root.add_child(a);a.rotation.y=PI
	var rig:Skeleton3D=a.find_children("*","Skeleton3D",true,false)[0]
	var anim:AnimationPlayer=a.find_children("*","AnimationPlayer",true,false)[0]
	anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL;anim.play("MouseRig")
	assert(rig.get_bone_count()==49 and absf(anim.get_animation("MouseRig").length-G.CLIP_LENGTH)<.00001)
	preload("res://gameplay/gait_retarget.gd").apply(anim.get_animation("MouseRig"))
	var ys:Array=[[],[],[],[]]
	var min_z:Array[float]=[INF,INF,INF,INF];var max_z:Array[float]=[-INF,-INF,-INF,-INF];var minima:Array[int]=[0,0,0,0]
	var names=["toes.L","toes.R","front_toes.L","front_toes.R"]
	for i in range(241):
		anim.seek(G.CLIP_LENGTH*float(i)/240.0,true);rig.force_update_all_bone_transforms()
		for j in range(4):
			var p:Transform3D=rig.global_transform*rig.get_bone_global_pose(rig.find_bone(names[j]))
			var tip:Vector3=p.origin+p.basis.y*(.065 if j<2 else .035)-Vector3.UP*.009
			var z:float=tip.z
			ys[j].append(tip.y)
			if z<min_z[j]:min_z[j]=z;minima[j]=i
			max_z[j]=maxf(max_z[j],z)
	var strides:Array[float]=[]
	for j in range(4):strides.append(max_z[j]-min_z[j])
	strides.sort();assert(absf((strides[1]+strides[2])*.5-G.STRIDE)<.0001)
	for i in range(4):
		var y:Array=ys[G.PAWS[i]];var threshold:float=lerpf(y.min(),y.max(),.22)
		var crossing:int=-1
		for j in range(1,y.size()):
			if y[j-1]>threshold and y[j]<=threshold:crossing=j;break
		assert(crossing>=0 and absf(float(crossing)/240.0-G.CONTACTS[i])<.005)
	print("GAIT_CALIBRATION_PASS 241 samples strides=",strides," contact_samples=",minima)
	a.queue_free();await process_frame;quit()
