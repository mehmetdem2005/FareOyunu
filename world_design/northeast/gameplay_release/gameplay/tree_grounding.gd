extends RefCounted
## Only roots are deformed to the terrain; the trunk remains vertical.
## All meshes are produced once at load, not per frame. Same PBR materials and LODs.
static func tree_mesh(source:Mesh)->ArrayMesh:
	var out:=ArrayMesh.new()
	for i in range(source.get_surface_count()):
		var mat:=source.surface_get_material(i)
		if mat!=null and mat.resource_name=="Root":continue
		var a:=source.surface_get_arrays(i)
		if mat!=null and mat.resource_name=="trunk_a":
			var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
			for j in range(v.size()):
				if v[j].y<.045:v[j].y=minf(v[j].y,-.48)
			a[Mesh.ARRAY_VERTEX]=v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		out.surface_set_material(out.get_surface_count()-1,mat)
	return out
static func root_surface(source:Mesh)->Array:
	for i in range(source.get_surface_count()):
		var mat:=source.surface_get_material(i)
		if mat!=null and mat.resource_name=="Root":return source.surface_get_arrays(i)
	return []
static func root_material(source:Mesh)->Material:
	for i in range(source.get_surface_count()):
		var mat:=source.surface_get_material(i)
		if mat!=null and mat.resource_name=="Root":return mat
	return null
static func fit_roots(source:Mesh,transforms:Array,data,center:Vector3)->ArrayMesh:
	var a:=root_surface(source)
	if a.is_empty():return null
	var sv:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var su:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var si:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var verts:=PackedVector3Array();var uv:=PackedVector2Array();var indices:=PackedInt32Array()
	for tx:Transform3D in transforms:
		var start:=verts.size()
		for j in range(sv.size()):
			var p:=tx*sv[j]
			var h:float=data.get_height(p)
			if is_finite(h):p.y=h+sv[j].y*tx.basis.y.length()-.06
			verts.append(p-center);uv.append(su[j])
		for i in si:indices.append(start+i)
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_INDEX]=indices
	var raw:=ArrayMesh.new();raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var st:=SurfaceTool.new();st.create_from(raw,0);st.generate_normals();st.generate_tangents()
	var result:=st.commit();result.surface_set_material(0,root_material(source));return result
static func footprint(source:Mesh)->float:
	var a:=root_surface(source)
	var radius:=0.0
	if not a.is_empty():
		for p:Vector3 in a[Mesh.ARRAY_VERTEX]:radius=maxf(radius,Vector2(p.x,p.z).length())
	return radius
