// Copyright © 2023-2026 Cory Petkovsek, Roope Palmroos, and Contributors.
// This shader is the minimum needed to allow the terrain to function, without any texturing.

shader_type spatial;
render_mode blend_mix,depth_draw_opaque,cull_back,diffuse_burley,specular_schlick_ggx,skip_vertex_transform;

/* This is an example stripped down shader with maximum performance in mind.
 * Only Autoshader/Base/Over/Blend/Holes/Colormap are supported.
 * Displacement is not enabled. Mesh Tesselation level must be set to 0.
 * All terrain normal calculations take place in vertex().
 *
 * Control map indices are processed such that each ID only requires reading ONCE.
 * The following features: projection, detiling, and paintable rotation / scale
 * cannot work with this method, without the additional samples required for blending
 * between same ID textures with different values across indices.
 */

// Defined Constants
#define MAX_REGIONS 64 // Match Terrain3DMaterial.max_regions. Set to 64-256 for mobile
#define COLOR_MAP vec4(1.0, 1.0, 1.0, 0.5)
#define DIV_255 0.003921568627450 // 1. / 255.

// Inline Functions
#define DECODE_BLEND(control) float(control >>14u & 0xFFu) * DIV_255
#define DECODE_AUTO(control) bool(control & 0x1u)
#define DECODE_BASE(control) int(control >>27u & 0x1Fu)
#define DECODE_OVER(control) int(control >>22u & 0x1Fu)
#define DECODE_HOLE(control) bool(control >>2u & 0x1u)

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
    #define fma(a, b, c) ((a) * (b) + (c))
    #define dFdxCoarse(a) dFdx(a)
    #define dFdyCoarse(a) dFdy(a)
#endif

// Private uniforms
group_uniforms private;
uniform vec3 _target_pos = vec3(0.f);
uniform float _mesh_size = 48.f;
uniform uint _background_mode = 1u; // NONE = 0, FLAT = 1, NOISE = 2
uniform uint _mouse_layer = 0x80000000u; // Layer 32
uniform float _vertex_spacing = 1.0;
uniform float _vertex_density = 1.0; // = 1./_vertex_spacing
uniform float _subdiv = 1.0;
uniform float _region_size = 1024.0;
uniform float _region_texel_size = 0.0009765625; // = 1./region_size
uniform int _region_map_size = 32;
uniform int _region_map[1024];
uniform vec2 _region_locations[MAX_REGIONS];
uniform float _texture_normal_depth_array[32];
uniform float _texture_ao_strength_array[32];
uniform float _texture_ao_affect_array[32];
uniform float _texture_roughness_mod_array[32];
uniform float _texture_uv_scale_array[32];
uniform vec4 _texture_color_array[32];
uniform highp sampler2DArray _height_maps : repeat_disable;
uniform highp sampler2DArray _control_maps : repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform highp sampler2DArray _texture_array_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform highp sampler2DArray _texture_array_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;

// Public uniforms
group_uniforms general_uniforms;
uniform float ground_level : hint_range(-1000., 1000.) = 0.0;
uniform float region_blend : hint_range(.001, 1., 0.001) = 0.25;
uniform bool flat_terrain_normals = false;
uniform bool textures_enabled = true;
uniform float blend_sharpness : hint_range(0, 1) = 0.5;
group_uniforms;

group_uniforms auto_shader;
uniform float auto_slope : hint_range(0, 10) = 1.0;
uniform float auto_height_reduction : hint_range(0, 1) = 0.1;
uniform int auto_base_texture : hint_range(0, 31) = 0;
uniform int auto_overlay_texture : hint_range(0, 31) = 1;
group_uniforms;

group_uniforms macro_variation;
uniform bool macro_variation_enabled = false;
uniform vec3 macro_variation1 : source_color = vec3(1.);
uniform vec3 macro_variation2 : source_color = vec3(1.);
uniform float macro_variation_slope : hint_range(0., 1.)  = 0.333;
uniform highp sampler2D noise_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float noise1_scale : hint_range(0.001, 1.) = 0.04; // Used for macro variation 1. Scaled up 10x
uniform float noise1_angle : hint_range(0, 6.283) = 0.;
uniform vec2 noise1_offset = vec2(0.5);
uniform float noise2_scale : hint_range(0.001, 1.) = 0.076; // Used for macro variation 2. Scaled up 10x
group_uniforms;

// Varyings & Types
varying vec3 v_vertex;
varying float v_vertex_xz_dist;
varying vec3 v_normal;
varying vec3 v_camera_pos;
varying mat3 TBN;

////////////////////////
// Vertex
////////////////////////

// Takes in world space XZ (UV) coordinates
// Returns ivec3 with:
// XY: (0 to _region_size - 1) coordinates within a region
// Z: layer index used for texturearrays, -1 if not in a region
ivec3 get_index_coord(const vec2 uv) {
	vec2 r_uv = round(uv);
	ivec2 pos = ivec2(floor(r_uv * _region_texel_size)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int map_val = 0;
	if (bounds != 0) { map_val = _region_map[pos.y * _region_map_size + pos.x]; }
	int raw_index = map_val - 1;
	// Real regions limited by max_regions
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	// Editor dummies are negative; keep them != -1 so the shader still sees a region
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	return ivec3(ivec2(mod(r_uv, _region_size)), layer_index);
}

// Takes in descaled (world_space / region_size) world to region space XZ (UV2) coordinates, returns vec3 with:
// XY: (0. to 1.) coordinates within a region
// Z: layer index used for texturearrays, -1 if not in a region
vec3 get_index_uv(const vec2 uv2) {
	ivec2 pos = ivec2(floor(uv2)) + (_region_map_size / 2);
	int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
	int map_val = 0;
	if (bounds != 0) { map_val = _region_map[pos.y * _region_map_size + pos.x]; }
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	vec2 local_uv = fract(uv2);
	if (layer_index >= 0 && layer_index < MAX_REGIONS) { local_uv = uv2 - _region_locations[layer_index]; }
	return vec3(local_uv, float(layer_index));
}

// Takes in world space XZ (UV) and returns if the coordinate should be part of the NONE background.
bool is_none_bg(const vec2 uv) {
	ivec3 center = get_index_coord(uv);
	// Away from a region border all four original rounded offsets land
	// in the same region. This also preserves negative editor dummy semantics.
	if (min(center.x,center.y)>=1 && max(center.x,center.y)<int(_region_size)-2) {
		return center.z == -1;
	}
	ivec4 regions = ivec4(
		get_index_coord(uv - vec2(0.5, 0.0)).z,
		get_index_coord(uv - vec2(0.0, 0.5)).z,
		get_index_coord(uv + vec2(1.0, 0.0)).z,
		get_index_coord(uv + vec2(0.0, 1.0)).z);
	return any(equal(regions, ivec4(-1)));
}

// Takes in UV2 region space coordinates, returns 1.0 or 0.0 if a region is present or not.
float check_region(const vec2 uv2) {
	ivec2 pos = ivec2(floor(uv2)) + (_region_map_size / 2);
    int bounds = int(uint(pos.x | pos.y) < uint(_region_map_size));
    int raw_index = -1;
	if (bounds != 0) { raw_index = _region_map[pos.y * _region_map_size + pos.x] - 1; }
    int is_valid = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	return float(is_valid);
}

// Takes in UV2 region space coordinates, returns a blend value (0 - 1 range) between empty, and valid regions
float get_region_blend(vec2 uv2) {
	uv2 -= 0.5011; // correct for floating point error
	const vec2 offset = vec2(0.0, 1.0);
	float a = check_region(uv2 + offset.xy);
	float b = check_region(uv2 + offset.yy);
	float c = check_region(uv2 + offset.yx);
	float d = check_region(uv2 + offset.xx);
	vec2 blend_factor = vec2(2.0 + 126.0 * (1.0 - region_blend));
	vec2 f = clamp(fract(uv2), 1e-6, 1.0 - 1e-6);
	vec2 w = 1.0 / (1.0 + exp(blend_factor * log((1.0 - f) / f)));
	float blend = mix(mix(d, c, w.x), mix(a, b, w.x), w.y);
	return (1.0 - blend) * 2.0;
}

// MOBILE_TERRAIN_V2: reuse region lookups, retain actual array bounds.
vec4 stock_height_fetch(ivec3 p, int lod) {
	if (any(lessThan(p,ivec3(0))) || any(greaterThanEqual(p,textureSize(_height_maps,lod)))) { return vec4(0.0); }
	return texelFetch(_height_maps,p,lod);
}
vec4 stock_control_fetch(ivec3 p, int lod) {
	if (any(lessThan(p,ivec3(0))) || any(greaterThanEqual(p,textureSize(_control_maps,lod)))) { return vec4(0.0); }
	return texelFetch(_control_maps,p,lod);
}
// Neighbor coordinates are integer offsets from an already rounded sample.
ivec3 stock_neighbor(ivec3 center, vec2 pos, ivec2 offset) {
	ivec2 p = center.xy + offset;
	if (all(equal(pos,round(pos))) && all(greaterThanEqual(p,ivec2(0))) && all(lessThan(p,ivec2(int(_region_size))))) {
		return ivec3(p,center.z);
	}
	return get_index_coord(pos + vec2(offset));
}
// Same three RF samples and arithmetic as V2. For an interior sample,
 // validate the entire stencil once instead of six independent checks.
vec3 stock_rf_stencil(ivec3 p, vec2 pos, ivec3 dims) {
	if (p.z>=0 && p.z<dims.z && all(greaterThanEqual(p.xy,ivec2(0))) &&
			all(lessThan(p.xy+ivec2(1),dims.xy)) &&
			all(lessThan(p.xy+ivec2(1),ivec2(int(_region_size)))) &&
			all(equal(pos,round(pos)))) {
		return vec3(texelFetch(_height_maps,p,0).r,
			texelFetch(_height_maps,p+ivec3(1,0,0),0).r,
			texelFetch(_height_maps,p+ivec3(0,1,0),0).r);
	}
	return vec3(stock_height_fetch(p,0).r,
		stock_height_fetch(stock_neighbor(p,pos,ivec2(1,0)),0).r,
		stock_height_fetch(stock_neighbor(p,pos,ivec2(0,1)),0).r);
}
float interpolated_height(vec2 pos) {
	const vec2 offsets = vec2(0, 1);
	vec2 index_id = floor(pos);
	ivec3 index[4];
	index[3] = get_index_coord(index_id);
	index[0] = stock_neighbor(index[3],index_id,ivec2(0,1));
	index[1] = stock_neighbor(index[3],index_id,ivec2(1,1));
	index[2] = stock_neighbor(index[3],index_id,ivec2(1,0));
	float h0 = stock_height_fetch( index[0], 0).r;
	float h1 = stock_height_fetch( index[1], 0).r;
	float h2 = stock_height_fetch( index[2], 0).r;
	float h3 = stock_height_fetch( index[3], 0).r;
	vec2 f = fract(pos);
	vec2 i = 1.0 - f;
	vec4 w = vec4(i.x * f.y, f.x * f.y, f.x * i.y, i.x * i.y);
	float h = h0 * w[0] + h1 * w[1] + h2 * w[2] + h3 * w[3];
	return h;
}

void vertex() {
	// Save Camera Position to varying for access in later functions
	v_camera_pos = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;

	// Get vertex of flat plane in world coordinates and set world UV
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	// Distance from target node to vertex on a flat plane
	v_vertex_xz_dist = length(v_vertex.xz - _target_pos.xz);

	// Geomorph vertex across clipmap LODs, set end and start for linear height interpolate
	float scale = MODEL_MATRIX[0][0];
	float inv_scale = 1.0 / scale;
	float max_xz = max(abs(v_vertex.x - _target_pos.x), abs(v_vertex.z - _target_pos.z));
	float vertex_lerp = smoothstep(0.0, 1.0, (max_xz * inv_scale - _mesh_size - 4.0) / (_mesh_size - 4.0));
	vec2 vertex_fract = fract(VERTEX.xz * 0.5) * 2.0;
	// For LOD0 morph from a regular grid to an alternating grid to align with LOD1+
	vec2 shift = (scale < _vertex_spacing / _subdiv + 1e-6) ? // LOD0 or not
		// Shift from regular to symmetric
		mix(vertex_fract, vec2(vertex_fract.x, -vertex_fract.y),
			round(fract(round(mod(v_vertex.z * inv_scale, 4.0)) *
			round(mod(v_vertex.x * inv_scale, 4.0)) * 0.25))) :
		// Symmetric shift
		vertex_fract * round((fract(v_vertex.xz * 0.25 * inv_scale) - 0.5) * 4.0);
	vec2 start_pos = v_vertex.xz * _vertex_density;
	vec2 end_pos = (v_vertex.xz - shift * scale) * _vertex_density;
	v_vertex.xz -= shift * scale * vertex_lerp;

	// UV coordinates in region space. 0-1 covers 1 region, 1-2 is the next region, etc.
	UV = v_vertex.xz * _vertex_density;

	// UV coordinates in region space + texel offset. Values are 0 to 1 within regions
	UV2 = fma(UV, vec2(_region_texel_size), vec2(0.5 * _region_texel_size));

	// Discard vertices for Holes. 1 lookup
	ivec3 v_region = get_index_coord(start_pos);
	uint control = floatBitsToUint(stock_control_fetch( v_region, 0)).r;
	bool hole = DECODE_HOLE(control);

	v_normal = vec3(0.0,1.0,0.0);
	// Show holes to all cameras except mouse camera (on exactly 1 layer)
	if ( !(CAMERA_VISIBLE_LAYERS == _mouse_layer) &&
			(hole || (_background_mode == 0u && is_none_bg(UV)))) {
		v_vertex.x = 0. / 0.;
	} else {
		// Set final vertex height, and vertex normal.
		float h, u, v;
		// This branch is static for each of the clipmap segments
		// Interpolated reads only occur where sub-texel values are required.
		if (scale < _vertex_spacing) {
			h = interpolated_height(UV);
			u = interpolated_height(UV + vec2(1, 0));
			v = interpolated_height(UV + vec2(0, 1));
		} else {
			ivec3 dims = textureSize(_height_maps,0);
			vec3 a = stock_rf_stencil(v_region,start_pos,dims);
			// Reuse already fetched values at identical sample positions.
			// Keep scalar mix even when a==b: exact intermediate rounding matters.
			vec3 b = a;
			if (any(notEqual(start_pos,end_pos))) {
				b = stock_rf_stencil(get_index_coord(end_pos),end_pos,dims);
			}
			h = mix(a.x,b.x,vertex_lerp);
			u = mix(a.y,b.y,vertex_lerp);
			v = mix(a.z,b.z,vertex_lerp);
		}

		// Apply background ground level and region blend
		vec2 ruv = UV * _region_texel_size;
		if (_background_mode != 0u) {
		h = mix(h, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv)));
		u = mix(u, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv + vec2(_region_texel_size, 0.0))));
		v = mix(v, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv + vec2(0.0, _region_texel_size))));
		}

		v_vertex.y = h;
		v_normal = normalize(vec3(h - u, _vertex_spacing, h - v));
	}

	// Convert model space to view space w/ skip_vertex_transform render mode
	VERTEX = (VIEW_MATRIX * vec4(v_vertex, 1.0)).xyz;

	// Apply terrain normals
	vec3 w_tangent = normalize(cross(v_normal, vec3(0.0, 0.0, 1.0)));
	vec3 w_binormal = normalize(cross(v_normal, w_tangent));
	TBN = mat3(w_tangent, w_binormal, v_normal);

	NORMAL = normalize((VIEW_MATRIX * vec4(v_normal, 0.0)).xyz);
	BINORMAL = normalize((VIEW_MATRIX * vec4(w_binormal, 0.0)).xyz);
	TANGENT = normalize((VIEW_MATRIX * vec4(w_tangent, 0.0)).xyz);
}

////////////////////////
// Fragment
////////////////////////

mat2 rotate_plane(float angle) {
	float c = cos(angle), s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

void fragment() {
	// Recover UVs
	vec2 uv = UV;
	vec2 uv2 = UV2;

	// Lookup offsets, ID and blend weight
	vec3 region_uv = get_index_uv(uv2);
	const vec3 offsets = vec3(0, 1, 2);
	vec2 index_id = floor(uv);
	vec2 weight = min(fract(uv), 1.0 - 1e-7);
	vec2 invert = 1.0 - weight;
	vec4 weights = vec4(
		invert.x * weight.y, // 0
		weight.x * weight.y, // 1
		weight.x * invert.y, // 2
		invert.x * invert.y  // 3
	);


	vec3 base_ddx = dFdxCoarse(v_vertex);
	vec3 base_ddy = dFdyCoarse(v_vertex);
	vec4 base_dd = vec4(base_ddx.xz, base_ddy.xz);
	// Calculate the effective mipmap for regionspace
	float region_mip = log2(max(length(base_ddx.xz), length(base_ddy.xz)) * _vertex_density);

	// Color map
	vec4 color_map = region_uv.z > -1.0 ? textureLod(_color_maps, region_uv, region_mip) : COLOR_MAP;

	if (flat_terrain_normals) {
		NORMAL = normalize(cross(dFdyCoarse(VERTEX),dFdxCoarse(VERTEX)));
		TANGENT = normalize(cross(NORMAL, VIEW_MATRIX[2].xyz));
		BINORMAL = normalize(cross(NORMAL, TANGENT));
	}

	// defaults
	vec4 normal_rough = vec4(0., 1., 0., 0.7);
	vec4 albedo_height = vec4(1.);
	float normal_map_depth = 1.;
	float ao = 1.0;
	float ao_affect = 0.;

	// Single-slot terrain (and empty editor assets) need no fragment control
	// map decoding at all. Holes are still evaluated in vertex().
	int material_count = min(min(textureSize(_texture_array_albedo, 0).z, textureSize(_texture_array_normal, 0).z), 32);
	if (textures_enabled && material_count > 0 && _texture_uv_scale_array[0] > 0.0) {
		if (material_count == 1) {
			float scale = _texture_uv_scale_array[0] * 0.5;
			vec2 tuv = fma(v_vertex.xz, vec2(scale), vec2(0.5));
			albedo_height = textureGrad(_texture_array_albedo, vec3(tuv,0.0), base_dd.xy*scale, base_dd.zw*scale);
			albedo_height.rgb *= _texture_color_array[0].rgb;
			normal_rough = textureGrad(_texture_array_normal, vec3(tuv,0.0), base_dd.xy*scale, base_dd.zw*scale);
			normal_rough.a = clamp(normal_rough.a + _texture_roughness_mod_array[0],0.0,1.0);
			normal_rough.xyz = fma(normal_rough.xzy,vec3(2.0),vec3(-1.0));
			float na = length(normal_rough.xyz)*2.0-1.0;
			ao = mix(na*na*_texture_ao_strength_array[0]+1.0-_texture_ao_strength_array[0],1.0,albedo_height.a*albedo_height.a);
			normal_map_depth = _texture_normal_depth_array[0];
			ao_affect = _texture_ao_affect_array[0];
		} else {
			ivec3 index[4];
			index[3]=get_index_coord(index_id);
			index[0]=stock_neighbor(index[3],index_id,ivec2(0,1));
			index[1]=stock_neighbor(index[3],index_id,ivec2(1,1));
			index[2]=stock_neighbor(index[3],index_id,ivec2(1,0));
			uvec4 control = floatBitsToUint(vec4(
				stock_control_fetch(index[0],0).r, stock_control_fetch(index[1],0).r,
				stock_control_fetch(index[2],0).r, stock_control_fetch(index[3],0).r));
			float auto_blend = clamp(fma(auto_slope*2.0,(v_normal.y-1.0),1.0)-auto_height_reduction*0.01*v_vertex.y,0.0,1.0);
			uvec4 is_auto = (control & uvec4(1u)) | uvec4(lessThan(ivec4(index[0].z,index[1].z,index[2].z,index[3].z),ivec4(0)));
			uint u_auto = (uint(clamp(auto_base_texture,0,material_count-1))<<27u) | (uint(clamp(auto_overlay_texture,0,material_count-1))<<22u) | ((uint(fma(auto_blend,255.0,0.5)) & 255u)<<14u);
			control = control*(1u-is_auto)+u_auto*is_auto;
			ivec4 ids0 = clamp(ivec4(control>>27u & uvec4(31u)),ivec4(0),ivec4(material_count-1));
			ivec4 ids1 = clamp(ivec4(control>>22u & uvec4(31u)),ivec4(0),ivec4(material_count-1));
			vec4 w1 = vec4(control>>14u & uvec4(255u))*DIV_255*weights;
			vec4 w0 = weights-w1;
			albedo_height=vec4(0.0);
			normal_rough=vec4(0.0);
			normal_map_depth=0.0;
			ao=0.0;
			ao_affect=0.0;
			float total_weight=0.0;
			float sharpness=fma(56.0,blend_sharpness,8.0);
			uint seen=0u;
			vec4 previous_normal=vec4(0.0,1.0,0.0,1.0);
			// Pure material interiors need no 4x2 candidate loop. Preserve the
			// exact original weight/normalization, including very small weights.
			int pure_id=ids0[0];
			bool pure=all(equal(ids0,ivec4(pure_id))) &&
				(all(equal(w1,vec4(0.0))) || all(equal(ids1,ivec4(pure_id))));
			if (pure) {
				int id=pure_id;
				float id_w=dot(w0,vec4(equal(ids0,ivec4(id))))+dot(w1,vec4(equal(ids1,ivec4(id))));
				if (id_w>0.0) {
					float scale=_texture_uv_scale_array[id]*0.5;
					vec2 tuv=fma(v_vertex.xz,vec2(scale),vec2(0.5));
					vec4 alb=textureGrad(_texture_array_albedo,vec3(tuv,float(id)),base_dd.xy*scale,base_dd.zw*scale);
					vec4 nrm=textureGrad(_texture_array_normal,vec3(tuv,float(id)),base_dd.xy*scale,base_dd.zw*scale);
					float world_normal=clamp(fma(TBN[0],vec3(previous_normal.x),fma(TBN[1],vec3(previous_normal.z),v_normal*vec3(previous_normal.y))).y,0.0,1.0);
					alb.rgb*=_texture_color_array[id].rgb;
					nrm.a=clamp(nrm.a+_texture_roughness_mod_array[id],0.0,1.0);
					nrm.xyz=fma(nrm.xzy,vec3(2.0),vec3(-1.0));
					previous_normal=nrm;
					float na=length(nrm.xyz)*2.0-1.0;
					float id_ao=mix(na*na*_texture_ao_strength_array[id]+1.0-_texture_ao_strength_array[id],1.0,alb.a*alb.a);
					float id_weight=exp2(sharpness*log2(max(id_w+alb.a*world_normal,1e-8)));
					albedo_height+=alb*id_weight;
					normal_rough+=nrm*id_weight;
					normal_map_depth+=_texture_normal_depth_array[id]*id_weight;
					ao+=id_ao*id_weight;
					ao_affect+=_texture_ao_affect_array[id]*id_weight;
					total_weight+=id_weight;

				}
			} else {
				// Read each contributing material once, not once per corner.
				for(int i=0;i<4;i++){
					for(int k=0;k<2;k++){
						int id=k==0?ids0[i]:ids1[i];
						uint bit=1u<<uint(id);
						if((seen & bit)!=0u){continue;}
						seen |= bit;
						float id_w=dot(w0,vec4(equal(ids0,ivec4(id))))+dot(w1,vec4(equal(ids1,ivec4(id))));
						if(id_w<=0.0){continue;}
						float scale=_texture_uv_scale_array[id]*0.5;
						vec2 tuv=fma(v_vertex.xz,vec2(scale),vec2(0.5));
						vec4 alb=textureGrad(_texture_array_albedo,vec3(tuv,float(id)),base_dd.xy*scale,base_dd.zw*scale);
						vec4 nrm=textureGrad(_texture_array_normal,vec3(tuv,float(id)),base_dd.xy*scale,base_dd.zw*scale);
						float world_normal=clamp(fma(TBN[0],vec3(previous_normal.x),fma(TBN[1],vec3(previous_normal.z),v_normal*vec3(previous_normal.y))).y,0.0,1.0);
						alb.rgb*=_texture_color_array[id].rgb;
						nrm.a=clamp(nrm.a+_texture_roughness_mod_array[id],0.0,1.0);
						nrm.xyz=fma(nrm.xzy,vec3(2.0),vec3(-1.0));
						previous_normal=nrm;
						float na=length(nrm.xyz)*2.0-1.0;
						float id_ao=mix(na*na*_texture_ao_strength_array[id]+1.0-_texture_ao_strength_array[id],1.0,alb.a*alb.a);
						float id_weight=exp2(sharpness*log2(max(id_w+alb.a*world_normal,1e-8)));
						albedo_height+=alb*id_weight;
						normal_rough+=nrm*id_weight;
						normal_map_depth+=_texture_normal_depth_array[id]*id_weight;
						ao+=id_ao*id_weight;
						ao_affect+=_texture_ao_affect_array[id]*id_weight;
						total_weight+=id_weight;
					}
				}

			}
			float inv=1.0/max(total_weight,1e-8);
			albedo_height*=inv;
			normal_rough*=inv;
			normal_map_depth*=inv;
			ao*=inv;
			ao_affect*=inv;
		}
	}

	// Macro variation. 2 lookups
	vec3 macrov = vec3(1.);
	if (macro_variation_enabled) {
		float noise1 = texture(noise_texture, (uv * noise1_scale * .1 + noise1_offset) * rotate_plane(noise1_angle)).r;
		float noise2 = texture(noise_texture, uv * noise2_scale * .1).r;
		macrov = mix(macro_variation1, vec3(1.), noise1);
		macrov *= mix(macro_variation2, vec3(1.), noise2);
		macrov = mix(vec3(1.0), macrov, clamp(v_normal.y + macro_variation_slope, 0., 1.));
	}

	// Wetness/roughness modifier, converting 0 - 1 range to -1 to 1 range, clamped to Godot roughness values
	float roughness = clamp(fma(color_map.a - 0.5, 2.0, normal_rough.a), 0., 1.);

	// Apply PBR
	ALBEDO = albedo_height.rgb * color_map.rgb * macrov;
	ROUGHNESS = roughness;
	SPECULAR = 1. - roughness;
	// Repack final normal map value.
	NORMAL_MAP = fma(normalize(normal_rough.xzy), vec3(0.5), vec3(0.5));
	NORMAL_MAP_DEPTH = normal_map_depth;

	AO = clamp(ao, 0., 1.);
	AO_LIGHT_AFFECT = ao_affect;

}
