extends SceneTree
const OUT="res://gameplay/assets/tree_quality/"
const ROOT="res://gameplay/assets/"
const CELL:int=128
const Q=preload("res://gameplay/tree_lod_quality.gd")
func _initialize():call_deferred("run")
func run():
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"scatter.json"));var f:=FileAccess.open(ROOT+"tree_ground.bin",FileAccess.READ)
	assert(f.get_32()==400)
	var cells:Dictionary={};var proxies:Array[Mesh]=[]
	for i in range(16):
		var source:Mesh=load(ROOT+"vegetation/pine_%d_hlod.res"%i);var compacted:=ArrayMesh.new()
		for j in range(source.get_surface_count()):
			var a:Array=source.surface_get_arrays(j);compacted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,Q.compact(a,a[Mesh.ARRAY_INDEX]))
		proxies.append(compacted)
	for a:Array in data.trees:
		var pos:=Vector3(a[0],f.get_float(),a[2]);var n:int=f.get_32();f.seek(f.get_position()+n*4);n=f.get_32();f.seek(f.get_position()+n*4)
		var key:=Vector2i(floori(pos.x/CELL),floori(pos.z/CELL));var scale_factor:float=a[4];var tx:=Transform3D(Basis(Vector3.UP,a[5]).scaled(Vector3.ONE*scale_factor),pos)
		if not cells.has(key):cells[key]=[]
		cells[key].append([int(a[3]),tx])
	assert(f.get_position()==f.get_length());f.close()
	var report:Dictionary={};var total:int=0
	for key:Vector2i in cells:
		var center:=Vector3(key.x*CELL,0,key.y*CELL);var out:=ArrayMesh.new();var tri:int=0
		for surf in range(2):
			var vertices:=PackedVector3Array();var normals:=PackedVector3Array();var tangents:=PackedFloat32Array();var uv:=PackedVector2Array();var indices:=PackedInt32Array()
			for row:Array in cells[key]:
				var source:Mesh=proxies[row[0]];var tx:Transform3D=row[1];var rot:Basis=tx.basis.orthonormalized();var a:Array=source.surface_get_arrays(surf);var old:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var oldn:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var oldt:PackedFloat32Array=a[Mesh.ARRAY_TANGENT];var oldu:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var offset:int=vertices.size()
				for i in range(old.size()):
					vertices.append(tx*old[i]-center);normals.append(rot*oldn[i]);uv.append(oldu[i]);var t:Vector3=rot*Vector3(oldt[i*4],oldt[i*4+1],oldt[i*4+2]);tangents.append_array(PackedFloat32Array([t.x,t.y,t.z,oldt[i*4+3]]))
				for id:int in a[Mesh.ARRAY_INDEX]:indices.append(offset+id)
			var arr:Array=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=vertices;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_TANGENT]=tangents;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_INDEX]=indices
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);out.surface_set_name(surf,["trunk_a","Needles"][surf]);tri+=indices.size()/3
		var name:String="cell_%d_%d"%[key.x,key.y];assert(ResourceSaver.save(out,OUT+name+".res",ResourceSaver.FLAG_COMPRESS)==OK)
		report[name]={"cell":[key.x,key.y],"count":cells[key].size(),"triangles":tri};total+=cells[key].size()
	assert(total==400);var out_file:=FileAccess.open(OUT+"cells.json",FileAccess.WRITE);out_file.store_string(JSON.stringify(report,"  "));out_file.close()
	print("TREE_HLOD_BAKE_PASS cells=",cells.size()," instances=",total);quit()
