extends RefCounted
# Narrow bounds repair for the generated upstream shader, not a replacement material.
# Keep valid reads and all lighting, LOD, derivatives and material calculations intact.
static func apply(material: Terrain3DMaterial, layers: int, fast: bool) -> Dictionary:
	if material==null:
		return {"ok":false,"reason":"missing material"}
	if layers<1 or layers>64:
		return {"ok":false,"reason":"invalid layer count"}
	material.shader_override_enabled=false
	material.shader_override=null
	material.shader_override_enabled=true
	var shader: Shader=material.shader_override
	if shader==null:
		return {"ok":false,"reason":"missing generated shader"}
	var original: String=shader.code
	var code: String=original
	var map_read: String="int map_val = _region_map[pos.y * _region_map_size + pos.x];"
	var uv_read: String="return vec3(uv2 - _region_locations[layer_index], float(layer_index));"
	var material_read: String="vec2 i_pos = fma(_region_locations[index.z], vec2(_region_size), vec2(index.xy));"
	if code.count(map_read)!=2 or code.count(uv_read)!=1 or code.count(material_read)!=1:
		material.shader_override_enabled=false
		return {"ok":false,"reason":"upstream shader anchors changed"}
	code=code.replace(map_read,"int map_val = 0;\n\tif (bounds != 0) { map_val = _region_map[pos.y * _region_map_size + pos.x]; }")
	code=code.replace(uv_read,"vec2 local_uv = fract(uv2);\n\tif (layer_index >= 0 && layer_index < MAX_REGIONS) { local_uv = uv2 - _region_locations[layer_index]; }\n\treturn vec3(local_uv, float(layer_index));")
	code=code.replace(material_read,"vec2 region_origin = floor(v_vertex.xz * _vertex_density * _region_texel_size);\n\tif (index.z >= 0 && index.z < MAX_REGIONS) { region_origin = _region_locations[index.z]; }\n\tvec2 i_pos = fma(region_origin, vec2(_region_size), vec2(index.xy));")
	var flat_read: String="int raw_index = _region_map[pos.y * _region_map_size + pos.x] - 1;"
	code=code.replace(flat_read,"int raw_index = -1;\n\tif (bounds != 0) { raw_index = _region_map[pos.y * _region_map_size + pos.x] - 1; }")
	var height_reads: int=code.count("texelFetch(_height_maps,")
	var control_reads: int=code.count("texelFetch(_control_maps,")
	if height_reads<6 or control_reads<4:
		material.shader_override_enabled=false
		return {"ok":false,"reason":"unexpected map read count"}
	code=code.replace("texelFetch(_height_maps,","stock_height_fetch(").replace("texelFetch(_control_maps,","stock_control_fetch(")
	var anchor: String="float interpolated_height(vec2 pos) {"
	if code.count(anchor)!=1:
		material.shader_override_enabled=false
		return {"ok":false,"reason":"unexpected helper anchor"}
	var helpers: String="""// Missing region is a zero-height / zero-control sample, not a negative texture layer.
vec4 stock_height_fetch(ivec3 p, int lod) {
	ivec3 dims = textureSize(_height_maps, lod);
	if (any(lessThan(p, ivec3(0))) || any(greaterThanEqual(p, dims))) { return vec4(0.0); }
	return texelFetch(_height_maps, p, lod);
}
vec4 stock_control_fetch(ivec3 p, int lod) {
	ivec3 dims = textureSize(_control_maps, lod);
	if (any(lessThan(p, ivec3(0))) || any(greaterThanEqual(p, dims))) { return vec4(0.0); }
	return texelFetch(_control_maps, p, lod);
}
"""
	if fast:
		# Coordinates originate from mod(region size) or the verified interior fast path.
		# All region layers have identical dimensions; keep explicit safety for every read.
		helpers=helpers.replace("textureSize(_height_maps, lod)","ivec3(int(_region_size),int(_region_size),"+str(layers)+")").replace("textureSize(_control_maps, lod)","ivec3(int(_region_size),int(_region_size),"+str(layers)+")")
	code=code.replace(anchor,helpers+"\n"+anchor)
	shader.code=code
	return {"ok":true,"fast_guard":fast,"layers":layers,"original_sha256":original.sha256_text(),"guarded_sha256":code.sha256_text(),"height_reads":height_reads,"control_reads":control_reads,"map_bounds":2}
