extends RefCounted
## Source-index LOD: the full-detail index set and all vertex attributes are immutable.
## Alpha-mask cards and root/collar geometry are never decimated by this pass.
const MAX_ERROR_PX:float=1.0
const HYSTERESIS:float=.12
const CROWN_BANDS:int=3
static func triangles(mesh:Mesh)->int:
	var n:int=0
	for i in range(mesh.get_surface_count()):
		var a:Array=mesh.surface_get_arrays(i);var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		n+=ix.size()/3 if not ix.is_empty() else a[Mesh.ARRAY_VERTEX].size()/3
	return n
static func focal_pixels(height:float,fov:float)->float:
	return maxf(height,1.0)/(2.0*tan(deg_to_rad(clampf(fov,1.0,179.0))*.5))
static func projected_error(error_m:float,scale_factor:float,distance:float,focal:float)->float:
	return error_m*scale_factor*focal/maxf(distance,.01)
static func choose(errors:Array,scale_factor:float,distance:float,focal:float,previous:int=-1)->int:
	var desired:int=0
	for i in range(errors.size()):
		if projected_error(float(errors[i]),scale_factor,distance,focal)<=MAX_ERROR_PX:desired=i+1
	if previous>=0 and previous<=errors.size():
		if desired>previous and projected_error(float(errors[desired-1]),scale_factor,distance,focal)>MAX_ERROR_PX*(1.0-HYSTERESIS):return previous
		if desired<previous and previous>0 and projected_error(float(errors[previous-1]),scale_factor,distance,focal)<MAX_ERROR_PX*(1.0+HYSTERESIS):return previous
	return desired
static func compact(a:Array,indices:PackedInt32Array)->Array:
	# Preserve every attribute byte for the vertices used by this spatial partition.
	var remap:Dictionary={};var used:=PackedInt32Array();var out_idx:=PackedInt32Array()
	for old:int in indices:
		if not remap.has(old):remap[old]=used.size();used.append(old)
		out_idx.append(remap[old])
	var out:Array=[];out.resize(Mesh.ARRAY_MAX)
	var n:int=a[Mesh.ARRAY_VERTEX].size()
	for k in range(Mesh.ARRAY_MAX):
		if k==Mesh.ARRAY_INDEX or a[k]==null:continue
		var src=a[k]
		if src.size()==0:continue
		assert(src.size()%n==0)
		var stride:int=src.size()/n;var dst=src.slice(0,0)
		for old:int in used:
			for j in range(stride):dst.append(src[old*stride+j])
		out[k]=dst
	out[Mesh.ARRAY_INDEX]=out_idx
	return out
static func source_parts(mesh:Mesh)->Array[ArrayMesh]:
	var parts:Array[ArrayMesh]=[]
	for i in range(CROWN_BANDS+1):parts.append(ArrayMesh.new())
	var bounds:AABB=mesh.get_aabb()
	# Trunk is isolated from the crown. At mouse level the crown may be entirely outside the view.
	for i in range(mesh.get_surface_count()):
		var mat:Material=mesh.surface_get_material(i);var name:String=mat.resource_name
		var a:Array=mesh.surface_get_arrays(i);var ix:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		if name!="bark" and name!="Needles":
			parts[0].add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,compact(a,ix));parts[0].surface_set_material(parts[0].get_surface_count()-1,mat);continue
		var buckets:Array[PackedInt32Array]=[]
		for j in range(CROWN_BANDS):buckets.append(PackedInt32Array())
		var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		for j in range(0,ix.size(),3):
			var y:float=(v[ix[j]].y+v[ix[j+1]].y+v[ix[j+2]].y)/3.0
			var band:int=clampi(floori((y-bounds.position.y)/maxf(bounds.size.y,.001)*CROWN_BANDS),0,CROWN_BANDS-1)
			buckets[band].append(ix[j]);buckets[band].append(ix[j+1]);buckets[band].append(ix[j+2])
		for j in range(CROWN_BANDS):
			if buckets[j].is_empty():continue
			var p:Mesh=parts[j+1];p.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,compact(a,buckets[j]));p.surface_set_material(p.get_surface_count()-1,mat)
	return parts
static func with_native_lods(mesh:Mesh)->ArrayMesh:
	var im:=ImporterMesh.from_mesh(mesh)
	im.generate_lods(25.0,0.0,[])
	var out:=ArrayMesh.new()
	for i in range(mesh.get_surface_count()):
		var mat:Material=mesh.surface_get_material(i);var lods:Dictionary={}
		var a:Array=mesh.surface_get_arrays(i)
		# Native LOD selection is screen-space; alpha cards remain byte-identical.
		if mat.resource_name!="Needles":
			var previous:int=a[Mesh.ARRAY_INDEX].size()
			for j in range(im.get_surface_lod_count(i)):
				var ix:PackedInt32Array=im.get_surface_lod_indices(i,j)
				var error:float=im.get_surface_lod_size(i,j)
				if error>0 and ix.size()>0 and ix.size()<previous:
					lods[error]=ix;previous=ix.size()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods)
		out.surface_set_material(i,mat);out.surface_set_name(i,mat.resource_name)
	return out
