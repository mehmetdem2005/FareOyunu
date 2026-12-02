extends SceneTree
const Land=preload("res://archipelago/landscape.gd")
const SRC:="res://archipelago/shadow_proxy.res"
const SECTOR:=64
const SPACING:=2
const GRID:=33

func _initialize() -> void:
	var land:=Land.new()
	var group:=Node3D.new()
	group.name="TerrainShadowProxy"
	var mat:=StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	var count:=0
	for sz in 8:
		for sx in 8:
			var vertices:=PackedVector3Array()
			var indices:=PackedInt32Array()
			vertices.resize(GRID*GRID)
			indices.resize((GRID-1)*(GRID-1)*6)
			for z in GRID:
				for x in GRID:
					var wx:=sx*SECTOR+x*SPACING
					var wz:=sz*SECTOR+z*SPACING
					var h:=land.height(minf(wx,511.75),minf(wz,511.75))
					if not is_finite(h):
						group.free()
						quit(1)
						return
					vertices[z*GRID+x]=Vector3(x*SPACING,h,z*SPACING)
					if x==GRID-1 or z==GRID-1:
						continue
					var v:=z*GRID+x
					var t:=(z*(GRID-1)+x)*6
					indices[t]=v
					indices[t+1]=v+1
					indices[t+2]=v+GRID
					indices[t+3]=v+1
					indices[t+4]=v+GRID+1
					indices[t+5]=v+GRID
			var arrays: Array=[]
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX]=vertices
			arrays[Mesh.ARRAY_INDEX]=indices
			var mesh:=ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var node:=MeshInstance3D.new()
			node.name="Shadow_%d_%d"%[sx,sz]
			node.mesh=mesh
			node.material_override=mat
			node.position=Vector3(sx*SECTOR,0,sz*SECTOR)
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			group.add_child(node)
			node.owner=group
			count+=indices.size()/3
	var scene:=PackedScene.new()
	var ok:=count==131072 and scene.pack(group)==OK and ResourceSaver.save(scene,SRC,ResourceSaver.FLAG_COMPRESS)==OK
	group.free()
	if ok:
		print("ARCHIPELAGO_SHADOW_PROXY_BAKED sectors=64 triangles=",count)
	quit(0 if ok else 1)
