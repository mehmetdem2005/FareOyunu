extends RefCounted
# Experimental read-only finite terrain renderer; Terrain3D remains data/physics authority.
const GRID:=32
const CELLS:=64 # 64 * 32 samples = 2048; 8m base tile at .25m.
const LAST:=2047
const CACHE_LIMIT:=96*1024*1024 # logical mesh payload cap, not measured VRAM
const ShaderCode=preload("res://baked_quadtree.gdshader")
var root: Node3D
var material: ShaderMaterial
var samples: Array[PackedFloat32Array]=[]
var meshes: Dictionary={}
var index_cache: Dictionary={}
var plans: Dictionary={}
var active: Dictionary={}
var bytes:=0
var builds:=0
var misses:=0
var build_ms:=0.0
var switched:=0
var last_cell:=Vector2i(-1,-1)
var error: String=""
var near_vertices:=0
var max_source_error:=0.0
var clipped_boundary_triangles:=0
var max_tile_area_error:=0.0

func initialize(t: Terrain3D, parent: Node3D) -> bool:
	if t.region_size!=512 or t.data.get_region_count()!=16 or t.vertex_spacing!=.25 or t.tessellation_level!=0:
		error="fixture geometry mismatch"
		return false
	for z in range(4):
		for x in range(4):
			var r: Terrain3DRegion=t.data.get_region(Vector2i(x,z))
			if r==null or r.height_map.get_format()!=Image.FORMAT_RF or r.control_map.get_format()!=Image.FORMAT_RF:
				error="source map format"
				return false
			var raw:=r.control_map.get_data().to_int32_array()
			if raw.size()!=512*512:
				error="control map size"
				return false
			for v in raw:
				if (v&4)!=0:
					error="holes unsupported"
					return false
			var a:=r.height_map.get_data().to_float32_array()
			if a.size()!=512*512:
				error="source height count"
				return false
			samples.append(a)
	root=Node3D.new()
	root.name="BakedQuadtreeExperiment"
	parent.add_child(root)
	root.visible=false
	material=ShaderMaterial.new()
	material.shader=ShaderCode
	var src: RID=t.material.get_material_rid()
	var dst: RID=material.get_rid()
	# Copy actual Terrain3D renderer parameters and array RIDs; no new albedo/color texture.
	for key in ["_target_pos","_mesh_size","_background_mode","_mouse_layer","_vertex_spacing","_vertex_density","_subdiv","_region_size","_region_texel_size","_region_map_size","_region_map","_region_locations","_texture_normal_depth_array","_texture_ao_strength_array","_texture_ao_affect_array","_texture_roughness_mod_array","_texture_uv_scale_array","_texture_color_array","_height_maps","_control_maps","_color_maps","_texture_array_albedo","_texture_array_normal","ground_level","region_blend","flat_terrain_normals","textures_enabled","blend_sharpness","auto_slope","auto_height_reduction","auto_base_texture","auto_overlay_texture","macro_variation_enabled","macro_variation1","macro_variation2","macro_variation_slope","noise_texture","noise1_scale","noise1_angle","noise1_offset","noise2_scale"]:
		var value: Variant=RenderingServer.material_get_param(src,key)
		if value!=null:
			RenderingServer.material_set_param(dst,key,value)
		elif key in ["_color_maps","_region_map","_region_locations","_texture_array_albedo","_texture_array_normal"]:
			error="missing source parameter "+key
			return false
	return true

func _height(x: int,z: int) -> float:
	if x<0 or z<0 or x>LAST or z>LAST:
		return 0.0
	return samples[(z>>9)*4+(x>>9)][(z&511)*512+(x&511)]

func cell_at(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x/8.0),0,CELLS-1),clampi(floori(p.z/8.0),0,CELLS-1))

func _select(out: Array[Vector3i], x: int,z: int,l: int,c: Vector2) -> void:
	var span:=1<<l
	var a:=Vector2(x,z)*8.0
	var b:=a+Vector2.ONE*span*8.0
	var d:=maxf(maxf(a.x-c.x,c.x-b.x),maxf(a.y-c.y,c.y-b.y))
	# Near level uses every .25m source sample. The next ring doubles step.
	if l>0 and d<12.0*span:
		var h:=span>>1
		for dz in [0,h]:
			for dx in [0,h]:
				_select(out,x+int(dx),z+int(dz),l-1,c)
	else:
		out.append(Vector3i(x,z,l))

func _owners(tiles: Array[Vector3i]) -> PackedInt32Array:
	var own:=PackedInt32Array()
	own.resize(CELLS*CELLS)
	own.fill(-1)
	for i in range(tiles.size()):
		var t: Vector3i=tiles[i]
		var n:=1<<t.z
		for z in range(t.y,t.y+n):
			for x in range(t.x,t.x+n):
				own[z*CELLS+x]=i
	return own

func plan(cell: Vector2i) -> Dictionary:
	if plans.has(cell):
		return plans[cell]
	var tiles: Array[Vector3i]=[]
	_select(tiles,0,0,6,(Vector2(cell)+Vector2(.5,.5))*8.0)
	var own:=_owners(tiles)
	# Enforce 2:1 neighbor LOD before generating edge-stitch index masks.
	for iteration in range(7):
		var split: Dictionary={}
		for z in range(CELLS):
			for x in range(CELLS):
				var i:=own[z*CELLS+x]
				for offset in [Vector2i(1,0),Vector2i(0,1)]:
					var q:=Vector2i(x,z)+Vector2i(offset)
					if q.x>=CELLS or q.y>=CELLS:
						continue
					var j:=own[q.y*CELLS+q.x]
					if tiles[i].z>tiles[j].z+1:
						split[i]=true
					elif tiles[j].z>tiles[i].z+1:
						split[j]=true
		if split.is_empty():
			break
		var next: Array[Vector3i]=[]
		for i in range(tiles.size()):
			var t: Vector3i=tiles[i]
			if not split.has(i):
				next.append(t)
			else:
				var h:=1<<(t.z-1)
				for dz in [0,h]:
					for dx in [0,h]:
						next.append(Vector3i(t.x+int(dx),t.y+int(dz),t.z-1))
		tiles=next
		own=_owners(tiles)
	for z in range(CELLS):
		for x in range(CELLS):
			var a:=own[z*CELLS+x]
			if a<0 or (x+1<CELLS and absi(tiles[a].z-tiles[own[z*CELLS+x+1]].z)>1) or (z+1<CELLS and absi(tiles[a].z-tiles[own[(z+1)*CELLS+x]].z)>1):
				error="invalid quadtree coverage or LOD adjacency"
				return {}
	var result: Dictionary={}
	for t in tiles:
		var n:=1<<t.z
		var mask:=0
		# One bit per edge: left, right, top, bottom. 2:1 enforced above.
		for k in range(n):
			if t.x>0 and tiles[own[(t.y+k)*CELLS+t.x-1]].z>t.z:
				mask|=1
			if t.x+n<CELLS and tiles[own[(t.y+k)*CELLS+t.x+n]].z>t.z:
				mask|=2
			if t.y>0 and tiles[own[(t.y-1)*CELLS+t.x+k]].z>t.z:
				mask|=4
			if t.y+n<CELLS and tiles[own[(t.y+n)*CELLS+t.x+k]].z>t.z:
				mask|=8
		result[Vector4i(t.x,t.y,t.z,mask)]=true
	plans[cell]=result
	return result

func _id(x: int,z: int,mask: int) -> int:
	if ((x==0 and (mask&1)!=0) or (x==GRID and (mask&2)!=0)) and (z&1)!=0:
		z-=1
	if ((z==0 and (mask&4)!=0) or (z==GRID and (mask&8)!=0)) and (x&1)!=0:
		x-=1
	return z*(GRID+1)+x

func _indices(mask: int,l: int) -> PackedInt32Array:
	var cache_key:=mask+16*int(l==0)
	if index_cache.has(cache_key):
		return index_cache[cache_key]
	var a:=PackedInt32Array()
	for z in range(GRID):
		for x in range(GRID):
			var p:=_id(x,z,mask)
			var q:=_id(x+1,z,mask)
			var r:=_id(x,z+1,mask)
			var s:=_id(x+1,z+1,mask)
			var tri:=PackedInt32Array([p,s,r,p,q,s]) if l>0 or (x+z)%2==0 else PackedInt32Array([p,q,r,r,q,s])
			for i in [0,3]:
				var k:=int(i)
				if tri[k]!=tri[k+1] and tri[k]!=tri[k+2] and tri[k+1]!=tri[k+2]:
					a.append(tri[k])
					a.append(tri[k+1])
					a.append(tri[k+2])
	index_cache[cache_key]=a
	return a

func build(k: Vector4i) -> bool:
	if meshes.has(k):
		return true
	var start:=Time.get_ticks_usec()
	var stride:=1<<k.z
	var v:=PackedVector3Array()
	var normals:=PackedVector3Array()
	v.resize((GRID+1)*(GRID+1))
	normals.resize(v.size())
	for z in range(GRID+1):
		for x in range(GRID+1):
			var gx:=mini(k.x*GRID+x*stride,LAST)
			var gz:=mini(k.y*GRID+z*stride,LAST)
			var h:=_height(gx,gz)
			if not is_finite(h):
				error="nonfinite height"
				return false
			var i:=z*(GRID+1)+x
			v[i]=Vector3(gx*.25,h,gz*.25)
			normals[i]=Vector3(h-_height(gx+1,gz),.25,h-_height(gx,gz+1)).normalized()
			if k.z==0:
				near_vertices+=1
				max_source_error=maxf(max_source_error,absf(v[i].y-h))
	var idx:=_indices(k.w,k.z)
	if idx.size()<GRID*GRID*3 or idx.size()%3!=0:
		error="invalid index count "+str(idx.size())
		return false
	# Only the last real RF sample exists: x/z=2047, never invent sample 2048.
	# The clipped outside strip can collapse at LOD0; remove only these known
	# zero-area faces and require exact projected coverage of the remaining tile.
	var valid:=PackedInt32Array()
	var projected_twice_area:=0.0
	var border:=float(LAST)*.25
	for q in range(0,idx.size(),3):
		var a:=idx[q]
		var b:=idx[q+1]
		var c:=idx[q+2]
		if mini(a,mini(b,c))<0 or maxi(a,maxi(b,c))>=v.size():
			error="index out of bounds"
			return false
		var cross: Vector3=(v[b]-v[a]).cross(v[c]-v[a])
		if cross.y==0.0:
			var outer_x: bool=v[a].x==border and v[b].x==border and v[c].x==border
			var outer_z: bool=v[a].z==border and v[b].z==border and v[c].z==border
			# Duplicate projected vertices at the clamped outer endpoint also
			# collapse a diagonal face which includes an interior vertex.
			var duplicate: bool=v[a]==v[b] or v[a]==v[c] or v[b]==v[c]
			var touches_outer: bool=maxf(v[a].x,maxf(v[b].x,v[c].x))==border or maxf(v[a].z,maxf(v[b].z,v[c].z))==border
			if not (outer_x or outer_z or (duplicate and touches_outer)):
				error="unexpected interior degenerate triangle"
				return false
			clipped_boundary_triangles+=1
			continue
		if cross.y>0.0:
			error="reversed terrain triangle"
			return false
		projected_twice_area-=cross.y
		valid.append(a)
		valid.append(b)
		valid.append(c)
	var expected: float=2.0*(v[GRID].x-v[0].x)*(v[GRID*(GRID+1)].z-v[0].z)
	var area_error:=absf(projected_twice_area-expected)
	max_tile_area_error=maxf(max_tile_area_error,area_error)
	if valid.is_empty() or area_error>0.0001:
		error="tile projected coverage mismatch "+str(area_error)
		return false
	idx=valid
	var estimate:=v.size()*24+idx.size()*4
	if bytes+estimate>CACHE_LIMIT:
		error="logical mesh cache budget exceeded"
		return false
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=idx
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if mesh.get_surface_count()!=1 or mesh.surface_get_array_len(0)!=v.size() or mesh.surface_get_array_index_len(0)!=idx.size():
		error="GPU mesh surface invalid"
		return false
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible=false
	root.add_child(node)
	meshes[k]=node
	bytes+=estimate
	builds+=1
	build_ms+=float(Time.get_ticks_usec()-start)/1000.0
	return true

func apply(p: Vector3) -> bool:
	var cell:=cell_at(p)
	if cell==last_cell:
		return true
	var wanted:=plan(cell)
	if wanted.is_empty():
		error="empty tile plan"
		return false
	for key in wanted:
		if not meshes.has(key):
			misses+=1
			if not build(key):
				return false
	for key in active:
		if not wanted.has(key):
			(meshes[key] as MeshInstance3D).visible=false
	for key in wanted:
		if not active.has(key):
			(meshes[key] as MeshInstance3D).visible=true
	active=wanted
	last_cell=cell
	switched+=1
	return true

func close() -> void:
	if is_instance_valid(root):
		root.queue_free()
	meshes.clear()
	active.clear()
	plans.clear()
	samples.clear()
