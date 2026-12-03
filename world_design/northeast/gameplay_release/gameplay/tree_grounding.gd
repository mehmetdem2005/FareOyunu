extends RefCounted
## Only roots are deformed to the terrain; the trunk remains vertical.
## All meshes are produced once at load, not per frame. Same PBR materials and LODs.
const COLLAR_HEIGHT:float=.28
static func tree_mesh(source:Mesh,trim_base:bool=false)->ArrayMesh:
	var out:=ArrayMesh.new()
	for i in range(source.get_surface_count()):
		var mat:=source.surface_get_material(i)
		if mat!=null and mat.resource_name=="Root":continue
		var a:=source.surface_get_arrays(i)
		if trim_base and mat!=null and mat.resource_name=="trunk_a":
			var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX];var keep:=PackedInt32Array()
			for j in range(0,idx.size(),3):
				if minf(v[idx[j]].y,minf(v[idx[j+1]].y,v[idx[j+2]].y))>=COLLAR_HEIGHT:
					keep.append(idx[j]);keep.append(idx[j+1]);keep.append(idx[j+2])
			a[Mesh.ARRAY_INDEX]=keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		out.surface_set_material(out.get_surface_count()-1,mat)
	return out
static func base_surface(source:Mesh)->Array:
	for i in range(source.get_surface_count()):
		var mat:=source.surface_get_material(i)
		if mat==null or mat.resource_name!="trunk_a":continue
		var a:=source.surface_get_arrays(i);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		var verts:=PackedVector3Array();var tex:=PackedVector2Array();var faces:=PackedInt32Array();var remap:Dictionary={}
		for j in range(0,idx.size(),3):
			if minf(v[idx[j]].y,minf(v[idx[j+1]].y,v[idx[j+2]].y))>=COLLAR_HEIGHT:continue
			for k in range(3):
				var original:int=idx[j+k]
				if not remap.has(original):remap[original]=verts.size();verts.append(v[original]);tex.append(uv[original])
				faces.append(remap[original])
		var out:Array=[];out.resize(Mesh.ARRAY_MAX);out[Mesh.ARRAY_VERTEX]=verts;out[Mesh.ARRAY_TEX_UV]=tex;out[Mesh.ARRAY_INDEX]=faces
		return out
	return []
static func base_material(source:Mesh)->Material:
	for i in range(source.get_surface_count()):
		var mat:=source.surface_get_material(i)
		if mat!=null and mat.resource_name=="trunk_a":return mat
	return null
static func fit_base(source:Mesh,transforms:Array,rows:Array,center:Vector3)->ArrayMesh:
	var a:=base_surface(source);var sv:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV];var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var verts:=PackedVector3Array();var tex:=PackedVector2Array();var faces:=PackedInt32Array()
	assert(rows.size()==transforms.size())
	var radius:float=footprint(source)
	for k in range(transforms.size()):
		var tx:Transform3D=transforms[k];var h:PackedFloat32Array=rows[k];assert(h.size()==sv.size())
		var start:int=verts.size()
		for j in range(sv.size()):
			var p:Vector3=tx*sv[j]
			# Move the lower collar only, keeping every upper seam vertex exact.
			var weight:float=1.0-smoothstep(0.0,COLLAR_HEIGHT,sv[j].y)
			p.y+=weight*(h[j]-tx.origin.y)
			if sv[j].y<=0.0:p.y=minf(p.y,h[j]-.04)
			var r:float=Vector2(sv[j].x,sv[j].z).length()/maxf(radius,.001)
			var fade:float=smoothstep(.25,.5,r)*(1.0-smoothstep(.12,COLLAR_HEIGHT,sv[j].y))
			p.y=lerpf(p.y,minf(p.y,h[j]-.12),fade)
			verts.append(p-center);tex.append(uv[j])
		for id in idx:faces.append(start+id)
	return finish_mesh(verts,tex,faces,base_material(source))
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
static func fit_roots(source:Mesh,transforms:Array,ground_rows:Array,center:Vector3)->ArrayMesh:
	var a:=root_surface(source)
	if a.is_empty():return null
	var sv:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var su:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var si:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var verts:=PackedVector3Array();var uv:=PackedVector2Array();var indices:=PackedInt32Array()
	var radius:float=footprint(source)
	assert(ground_rows.size()==transforms.size())
	for k in range(transforms.size()):
		var tx:Transform3D=transforms[k];var ground:PackedFloat32Array=ground_rows[k]
		assert(ground.size()==sv.size())
		var start:=verts.size()
		for j in range(sv.size()):
			var p:=tx*sv[j]
			var r:float=Vector2(sv[j].x,sv[j].z).length()/maxf(radius,.001)
			var w:float=smoothstep(.22,.65,r)
			# Collar retains the original trunk-relative profile; distal roots follow
			# baked collision heights and terminate underneath the ground.
			p.y+=w*(ground[j]-tx.origin.y-.08)
			# The original lower root envelope may not hang above the terrain.
			# Positive collar vertices remain attached to the trunk.
			if sv[j].y<-.005:p.y=minf(p.y,ground[j]-.04)
			if r>.45:p.y=minf(p.y,ground[j]+lerpf(.04,-.15,smoothstep(.45,1.0,r)))
			verts.append(p-center);uv.append(su[j])
		for i in si:indices.append(start+i)
	return finish_mesh(verts,uv,indices,root_material(source))
static func finish_mesh(verts:PackedVector3Array,uv:PackedVector2Array,indices:PackedInt32Array,material:Material)->ArrayMesh:
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_INDEX]=indices
	var raw:=ArrayMesh.new();raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var st:=SurfaceTool.new();st.create_from(raw,0);st.generate_normals();st.generate_tangents()
	var result:=st.commit();result.surface_set_material(0,material);return result
static func footprint(source:Mesh)->float:
	var a:=root_surface(source)
	var radius:=0.0
	if not a.is_empty():
		for p:Vector3 in a[Mesh.ARRAY_VERTEX]:radius=maxf(radius,Vector2(p.x,p.z).length())
	return radius
