extends RefCounted
# Exact source identity is verified by acquisition workflow. No lookalike fallback.
const PATH="res://gameplay/trex/assets/trex.glb"
static var shared_scene:PackedScene
static var clips:Dictionary={}
static var bounds:AABB
static func prepare()->bool:
	if shared_scene!=null:return true
	if not FileAccess.file_exists(PATH):return false
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(PATH,state)!=OK:return false
	var node:=doc.generate_scene(state) as Node3D
	if node==null:return false
	var found:=node.find_children("*","AnimationPlayer",true,false)
	if found.is_empty():
		node.free();return false
	var anim:=found[0] as AnimationPlayer
	for name:StringName in anim.get_animation_list():
		var lower:=String(name).to_lower()
		for key:String in ["run","roar","idle","walk"]:
			if lower.contains(key) and not clips.has(key):clips[key]=name
	if not clips.has("run") or not clips.has("roar") or not clips.has("idle"):
		print("TREX_CLIPS_MISSING ",anim.get_animation_list());node.free();return false
	var first:=true
	for item in node.find_children("*","MeshInstance3D",true,false):
		var mesh:=item as MeshInstance3D
		if mesh.mesh==null:continue
		var xf:=mesh.transform
		var parent:=mesh.get_parent()
		while parent is Node3D and parent!=node:
			xf=parent.transform*xf;parent=parent.get_parent()
		var box:AABB=xf*mesh.get_aabb()
		bounds=box if first else bounds.merge(box)
		first=false
		mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if first or maxf(bounds.size.x,bounds.size.z)<.001:
		node.free();return false
	# Ensure all descendants belong to the packed model, shared resources reused.
	for child in node.find_children("*","",true,false):child.owner=node
	shared_scene=PackedScene.new()
	var err:=shared_scene.pack(node)
	node.free()
	if err!=OK:
		shared_scene=null;return false
	print("TREX_ASSET_READY ",clips," bounds=",bounds)
	return true
static func instantiate_visual(parent:Node3D)->AnimationPlayer:
	var pivot:=Node3D.new()
	pivot.name="TrexVisual";parent.add_child(pivot)
	var imported:=shared_scene.instantiate() as Node3D
	pivot.add_child(imported)
	var factor:float=20.0/maxf(bounds.size.x,bounds.size.z)
	imported.position=-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
	imported.scale*=factor
	# Forward orientation can be calibrated from the source after visual test.
	pivot.rotation.y=PI # GLB head points +Z; character movement faces -Z.
	var anim:=imported.find_children("*","AnimationPlayer",true,false)[0] as AnimationPlayer
	for key:String in clips:
		var clip:Animation=anim.get_animation(clips[key])
		clip.loop_mode=Animation.LOOP_NONE if key=="roar" else Animation.LOOP_LINEAR
	return anim
