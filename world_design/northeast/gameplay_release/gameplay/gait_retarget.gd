extends RefCounted
## Amplify only animated limb rotation around its mean. Preserve bone lengths,
## all torso/tail tracks, authored timing and the original source GLB.
const AMPLITUDE:float=2.4
static func apply(clip:Animation,amplitude:float=AMPLITUDE):
	for track in range(clip.get_track_count()):
		if clip.track_get_type(track)!=Animation.TYPE_ROTATION_3D:continue
		var name:String=str(clip.track_get_path(track)).get_slice(":",1)
		if not (name.begins_with("thigh.") or name.begins_with("shin.") or name.begins_with("foot.") or name.begins_with("toes.") or name.begins_with("upper_arm.") or name.begins_with("forearm.") or name.begins_with("hand.") or name.begins_with("front_toes.")):continue
		var count:int=clip.track_get_key_count(track)
		if count<2:continue
		var reference:Quaternion=clip.track_get_key_value(track,0)
		var sum:=Quaternion(0,0,0,0)
		for j in range(count):
			var q:Quaternion=clip.track_get_key_value(track,j)
			if q.dot(reference)<0.0:q=-q
			sum+=q
		var center:Quaternion=sum.normalized()
		for j in range(count):
			var q:Quaternion=clip.track_get_key_value(track,j)
			var rel:Quaternion=(center.inverse()*q).normalized()
			if rel.w<0.0:rel=-rel
			var axis:=Vector3(rel.x,rel.y,rel.z)
			var angle:float=2.0*atan2(axis.length(),rel.w)
			if axis.length_squared()<1e-12:continue
			clip.track_set_key_value(track,j,(center*Quaternion(axis.normalized(),angle*amplitude)).normalized())
