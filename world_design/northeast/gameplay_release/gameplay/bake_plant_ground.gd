extends SceneTree
const FILE="res://gameplay/assets/vegetation/layout.bin"
func _initialize():call_deferred("run")
func run():
	var scene=load("res://Kuzeydogu_Adasi.tscn").instantiate();root.add_child(scene)
	var terrain:Terrain3D=scene.get_node("Terrain3D");terrain.collision_mode=3
	for i in range(10):await physics_frame
	var space:PhysicsDirectSpaceState3D=scene.get_world_3d().direct_space_state
	var ray:=PhysicsRayQueryParameters3D.new();ray.collision_mask=1;ray.collide_with_areas=false
	var raw:=FileAccess.get_file_as_bytes(FILE);var hits:int=0;var missing:int=0;var max_delta:float=0.0
	for i in range(0,raw.size(),24):
		var x:float=raw.decode_float(i);var z:float=raw.decode_float(i+4);var y:float=raw.decode_float(i+8)
		ray.from=Vector3(x,y+5,z);ray.to=Vector3(x,y-5,z)
		var hit:Dictionary=space.intersect_ray(ray)
		if hit.is_empty():
			ray.from+=Vector3(.007,0,.011);ray.to+=Vector3(.007,0,.011);hit=space.intersect_ray(ray)
		if hit.is_empty():missing+=1;continue
		var ground:float=hit.position.y
		max_delta=maxf(max_delta,absf(y-ground));raw.encode_float(i+8,ground-.025);hits+=1
		if int(raw.decode_float(i+12))==4:raw.encode_float(i+16,raw.decode_float(i+16)*.30)
	assert(missing==0,"Missing plant grounding: %d"%missing)
	var f:=FileAccess.open(FILE,FileAccess.WRITE);f.store_buffer(raw);f.close()
	print("PLANT_GROUND_PASS ",hits," max_correction=",max_delta," missing=",missing)
	scene.queue_free();await process_frame;quit()
