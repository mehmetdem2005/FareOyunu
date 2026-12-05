extends SceneTree
const VEG=preload("res://gameplay/vegetation_stream.gd")
const POLICY=preload("res://gameplay/visibility_policy.gd")
const CERT=preload("res://gameplay/vegetation_lod_certificate.gd")
func _initialize():call_deferred("run")
func legacy(d:float,prev:int,near:float,far:float)->int:
	var t:int=0 if d<near else (1 if d<far else 2)
	if prev==0 and d<near+3:t=0
	elif prev==1 and d>=near-3 and d<far+3:t=1
	elif prev==2 and d>=far-3:t=2
	return t
func make_stream(actor:Node3D,enabled:bool)->Node3D:
	var v=VEG.new()
	v.actor=actor
	v.certificate_enabled=enabled
	for i in range(5):
		v.near_meshes.append(BoxMesh.new())
		v.far_meshes.append(SphereMesh.new())
	for z in range(-5,6):
		for x in range(-5,6):
			var key:=Vector2i(x,z)
			var gs:Array=[]
			for i in range(5):
				var n:=MultiMeshInstance3D.new()
				var mm:=MultiMesh.new()
				mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=v.far_meshes[i];mm.instance_count=1
				n.multimesh=mm
				v.add_child(n)
				gs.append({"node":n,"variant":i,"tier":-1,"bounds":AABB(Vector3(x*24+i*2,0,z*24+i*2),Vector3(3+i,2,3+i))})
			v.loaded[key]={"groups":gs}
	return v
func run():
	var a:=Node3D.new();root.add_child(a)
	var old=make_stream(a,false);var candidate=make_stream(a,true)
	var rng:=RandomNumberGenerator.new();rng.seed=59021
	var cases:=0
	for near:float in [12.0,20.0]:
		var far:float=53.0 if near==12.0 else 104.0
		for prev in [-1,0,1,2]:
			for boundary:float in [0.0,near-3,near,near+3,far-3,far,far+3,150.0]:
				for delta:float in [-0.02,-0.00001,0.0,0.00001,0.02]:
					var d:=maxf(0.0,boundary+delta)
					var t:=CERT.tier(d,prev,near,far)
					assert(t==legacy(d,prev,near,far))
					var r:=CERT.safe_radius(d,t,near,far)
					if r>0.0:
						for move:float in [-r*.999,r*.999,0.0]:
							assert(legacy(maxf(0.0,d+move),t,near,far)==t)
					cases+=1
	var old_us:int=0;var new_us:int=0
	var old_count:int=0;var new_count:int=0;var skips:int=0
	var pos:=Vector3.ZERO
	for i in range(600):
		if i%79==0:pos=Vector3(rng.randf_range(-150,150),0,rng.randf_range(-150,150))
		else:pos+=Vector3(rng.randf_range(-2,2),0,rng.randf_range(-2,2))
		a.position=pos
		var start:=Time.get_ticks_usec()
		old.refresh();old_us+=Time.get_ticks_usec()-start
		start=Time.get_ticks_usec()
		candidate.refresh();new_us+=Time.get_ticks_usec()-start
		for k in old.loaded:
			for g in range(5):
				var x:Dictionary=old.loaded[k].groups[g];var y:Dictionary=candidate.loaded[k].groups[g]
				assert(x.tier==y.tier and x.node.visible==y.node.visible,"tier mismatch at step %d cell %s"%[i,str(k)])
				if x.tier!=2:
					assert((x.node.multimesh.mesh is BoxMesh)==(y.node.multimesh.mesh is BoxMesh))
	# Fresh installation must not inherit a certificate; evictions remove dictionary.
	var key:=Vector2i(0,0)
	candidate.loaded[key].erase("lod_anchor");candidate.loaded[key].erase("lod_radius")
	candidate.refresh_cell(key)
	assert(candidate.loaded[key].has("lod_anchor"))
	old_count=old.diag_group_checks;new_count=candidate.diag_group_checks;skips=candidate.diag_cell_skips
	assert(skips>0 and new_count<old_count)
	print("FARE_R1_VEGETATION_PASS ",JSON.stringify({"boundary_cases":cases,"steps":600,"groups":605,"baseline_checks":old_count,"candidate_checks":new_count,"cell_skips":skips,"baseline_us":old_us,"candidate_us":new_us,"tier_mismatches":0,"device_tested":false}))
	old.free();candidate.free();a.free();quit()
