extends SceneTree
const G=preload("res://gameplay/tree_grounding.gd")
const Q=preload("res://gameplay/tree_lod_quality.gd")
const OUT="user://v57_tree_render/"
func _initialize():call_deferred("run")
func add_mesh(parent:Node3D,mesh:Mesh)->MultiMeshInstance3D:
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=mesh;mm.instance_count=1;mm.set_instance_transform(0,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*10.0),Vector3.ZERO))
	mm.custom_aabb=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*10.0),Vector3.ZERO)*mesh.get_aabb()
	var n:=MultiMeshInstance3D.new();n.multimesh=mm;n.cast_shadow=0;parent.add_child(n);return n
func restore_materials(m:Mesh,source:Mesh):
	var mats:Dictionary={}
	for i in range(source.get_surface_count()):
		var mat:Material=source.surface_get_material(i);mats[mat.resource_name]=mat
	for i in range(m.get_surface_count()):m.surface_set_material(i,mats[m.surface_get_name(i)])
func snap(path:String)->Dictionary:
	for i in range(3):await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image();assert(im.save_png(path)==OK)
	return {"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),"draws":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),"objects":int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))}
func run():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	root.size=Vector2i(960,540);root.scaling_3d_scale=.75;root.mesh_lod_threshold=1.0
	var scene:=Node3D.new();root.add_child(scene)
	var world:=WorldEnvironment.new();var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.60,.71,.78);env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color(.79,.83,.89);env.ambient_light_energy=.57;world.environment=env;scene.add_child(world)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-48,-35,0);sun.light_energy=.95;sun.shadow_enabled=false;scene.add_child(sun)
	var camera:=Camera3D.new();scene.add_child(camera);camera.fov=62;camera.near=.055;camera.far=1850;camera.make_current()
	var doc:=GLTFDocument.new();var st:=GLTFState.new();assert(doc.append_from_file("res://gameplay/assets/pine_seed_variants.glb",st)==OK)
	var gltf:=doc.generate_scene(st);var meshes:Dictionary={};var rows:Array=[]
	for n in gltf.find_children("*","MeshInstance3D",true,false):meshes[str(n.name)]=n.mesh
	for variant in range(16):
		var source:Mesh=G.tree_mesh(meshes["Pine_%d_LOD0"%variant],true)
		var mid:Mesh=G.tree_mesh(meshes["Pine_%d_LOD1"%variant])
		var high_parent:=Node3D.new();scene.add_child(high_parent);add_mesh(high_parent,source)
		var high_new:=Node3D.new();scene.add_child(high_new)
		for j in range(4):
			var m:Mesh=load("res://gameplay/assets/tree_quality/pine_%d_part_%d.res"%[variant,j]);restore_materials(m,source);add_mesh(high_new,m).lod_bias=2.0
		var mid_parent:=Node3D.new();scene.add_child(mid_parent);add_mesh(mid_parent,mid)
		var mid_new:=Node3D.new();scene.add_child(mid_new)
		var m:Mesh=load("res://gameplay/assets/tree_quality/pine_%d_mid.res"%variant);restore_materials(m,mid);add_mesh(mid_new,m).lod_bias=1.5
		var h:float=source.get_aabb().size.y*10.0
		for spec in [["trunk",Vector3(0,1,4),Vector3(0,1,0),false],["near_crown",Vector3(0,2,25),Vector3(0,h*.65,0),false],["mid",Vector3(0,2,80),Vector3(0,h*.5,0),true]]:
			camera.position=spec[1];camera.look_at(spec[2]);var is_mid:bool=spec[3]
			high_parent.visible=not is_mid;high_new.visible=false;mid_parent.visible=is_mid;mid_new.visible=false
			var prefix:String="%d_%s"%[variant,spec[0]];var before:Dictionary=await snap(OUT+prefix+"_old.png")
			high_parent.visible=false;high_new.visible=not is_mid;mid_parent.visible=false;mid_new.visible=is_mid
			var after:Dictionary=await snap(OUT+prefix+"_new.png")
			rows.append({"variant":variant,"view":spec[0],"before":before,"after":after});print("TREE_RENDER ",JSON.stringify(rows[-1]))
		for n in [high_parent,high_new,mid_parent,mid_new]:n.free()
	var f:=FileAccess.open(OUT+"counts.json",FileAccess.WRITE);f.store_string(JSON.stringify(rows,"  "));f.close()
	print("TREE_RENDER_PASS cases=",rows.size());gltf.free();scene.free();quit()
