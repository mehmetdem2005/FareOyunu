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
uniform highp sampler2DArray _height_maps : filter_nearest, repeat_disable;
uniform highp sampler2DArray _control_maps : filter_nearest, repeat_disable;
uniform highp sampler2DArray _color_maps : source_color, filter_linear_mipmap, repeat_disable;
uniform highp sampler2DArray _texture_array_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform highp sampler2DArray _texture_array_normal : hint_normal, filter_linear_mipmap, repeat_enable;
group_uniforms;

// Public uniforms
group_uniforms general_uniforms;
uniform float ground_level : hint_range(-1000., 1000.) = 0.0;
uniform float region_blend : hint_range(.001, 1., 0.001) = 0.25;
uniform bool flat_terrain_normals = false;
uniform bool textures_enabled = false;
uniform int tf_pbr_preview_slot = -1;
uniform bool tf_control_paint_enabled = false;
uniform int tf_active_material_count = 0;
uniform int tf_pbr_debug_channel = 0;
uniform bool tf_height_blend_enabled = false;
uniform float tf_height_blend_strength : hint_range(0.0, 2.0, 0.05) = 1.0;
uniform bool tf_exact_pbr_skip = true;
uniform float tf_relief_far_start : hint_range(0.0, 100.0, 1.0) = 24.0;
uniform bool tf_relief_footprint_fade = true;
uniform bool tf_triplanar_enabled = false;
uniform float tf_pbr_relief : hint_range(0.0, 0.05, 0.001) = 0.015;
uniform float blend_sharpness : hint_range(0, 1) = 0.5;
group_uniforms;

group_uniforms auto_shader;
uniform float auto_slope : hint_range(0, 10) = 1.0;
uniform float auto_height_reduction : hint_range(0, 1) = 0.1;
uniform int auto_base_texture : hint_range(0, 31) = 0;
uniform int auto_overlay_texture : hint_range(0, 31) = 1;
group_uniforms;

// The world shader has its own procedural color variation. No native noise texture.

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
	ivec2 safe_pos = clamp(pos, ivec2(0), ivec2(_region_map_size - 1));
	int map_val = _region_map[safe_pos.y * _region_map_size + safe_pos.x];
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
	ivec2 safe_pos = clamp(pos, ivec2(0), ivec2(_region_map_size - 1));
	int map_val = _region_map[safe_pos.y * _region_map_size + safe_pos.x];
	int raw_index = map_val - 1;
	int is_region = bounds * int(raw_index >= 0) * int(raw_index < MAX_REGIONS);
	int is_dummy = bounds * int(map_val < 0);
	int layer_index = is_region * raw_index
	               + is_dummy * (map_val - 1)
	               - (1 - is_region - is_dummy);
	// Keep the missing-region sentinel, but never index a uniform array with it.
	int safe_layer = clamp(layer_index, 0, MAX_REGIONS - 1);
	return vec3(uv2 - _region_locations[safe_layer], float(layer_index));
}

// Takes in world space XZ (UV) and returns if the coordinate should be part of the NONE background.
bool is_none_bg(const vec2 uv) {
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
    ivec2 safe_pos = clamp(pos, ivec2(0), ivec2(_region_map_size - 1));
    int raw_index = _region_map[safe_pos.y * _region_map_size + safe_pos.x] - 1;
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

// Invalid region indices are not valid texelFetch layer coordinates.
// Missing data remains missing for the NONE background; ground_level is used
// only as a defined sample for boundary normals/morphs, not as a new region.
// TERRAFORGE_PACKED_RF_V1 -- native upload contract, little-endian raw 32-bit words.
uint tf_unpack_word(vec4 rgba) {
	uvec4 bytes = uvec4(round(clamp(rgba, vec4(0.0), vec4(1.0))*255.0));
	return bytes.r | (bytes.g << 8u) | (bytes.b << 16u) | (bytes.a << 24u);
}

float sample_height(ivec3 coord) {
	if (coord.z < 0 || coord.z >= MAX_REGIONS) {
		return ground_level;
	}
	return uintBitsToFloat(tf_unpack_word(texelFetch(_height_maps, coord, 0)));
}

uint sample_control(ivec3 coord) {
	if (coord.z < 0 || coord.z >= MAX_REGIONS) {
		return 0u;
	}
	return tf_unpack_word(texelFetch(_control_maps, coord, 0));
}

float interpolated_height(vec2 pos) {
	const vec2 offsets = vec2(0, 1);
	vec2 index_id = floor(pos);
	ivec3 index[4];
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);
	float h0 = sample_height(index[0]);
	float h1 = sample_height(index[1]);
	float h2 = sample_height(index[2]);
	float h3 = sample_height(index[3]);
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
	uint control = sample_control(v_region);
	bool hole = DECODE_HOLE(control);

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
		} else if (vertex_lerp <= 0.0 || all(equal(shift, vec2(0.0)))) {
			// Exact morph endpoints and unchanged grid vertices need only one
			// sample set. Preserve the native grid, normals and morph band.
			h = sample_height(v_region);
			u = sample_height(get_index_coord(start_pos + vec2(1, 0)));
			v = sample_height(get_index_coord(start_pos + vec2(0, 1)));
		} else if (vertex_lerp >= 1.0) {
			h = sample_height(get_index_coord(end_pos));
			u = sample_height(get_index_coord(end_pos + vec2(1, 0)));
			v = sample_height(get_index_coord(end_pos + vec2(0, 1)));
		} else {
			ivec3 coord_a = v_region;
			ivec3 coord_b = get_index_coord(end_pos);
			ivec3 coord_ua = get_index_coord(start_pos + vec2(1, 0));
			ivec3 coord_ub = get_index_coord(end_pos + vec2(1, 0));
			ivec3 coord_va = get_index_coord(start_pos + vec2(0, 1));
			ivec3 coord_vb = get_index_coord(end_pos + vec2(0, 1));
			h = mix(sample_height(coord_a), sample_height(coord_b), vertex_lerp);
			u = mix(sample_height(coord_ua), sample_height(coord_ub), vertex_lerp);
			v = mix(sample_height(coord_va), sample_height(coord_vb), vertex_lerp);
		}

		// Apply background ground level and region blend
		vec2 ruv = UV * _region_texel_size;
		h = mix(h, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv)));
		u = mix(u, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv + vec2(_region_texel_size, 0.0))));
		v = mix(v, ground_level, smoothstep(0.0, 1.0, get_region_blend(ruv + vec2(0.0, _region_texel_size))));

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

// World surface: four original seamless color maps, one slope/elevation blend.
uniform sampler2D soil_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap, repeat_enable;
// Explicit opt-in. Near material and default reference remain unchanged.
uniform bool far_exact_texture_skip = false;
uniform float far_texture_skip_start_m : hint_range(16.0, 512.0, 1.0) = 64.0;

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

	ivec3 index[4];
	// control map lookups, used for some normal lookups as well
	index[0] = get_index_coord(index_id + offsets.xy);
	index[1] = get_index_coord(index_id + offsets.yy);
	index[2] = get_index_coord(index_id + offsets.yx);
	index[3] = get_index_coord(index_id + offsets.xx);

	vec3 base_ddx = dFdxCoarse(v_vertex);
	vec3 base_ddy = dFdyCoarse(v_vertex);
	vec4 base_dd = vec4(base_ddx.xz, base_ddy.xz);
	// Calculate the effective mipmap for regionspace
	float region_mip = log2(max(length(base_ddx.xz), length(base_ddy.xz)) * _vertex_density);

	// Color map
	vec4 color_map = region_uv.z >= 0.0 && region_uv.z < float(MAX_REGIONS) ? textureLod(_color_maps, region_uv, region_mip) : COLOR_MAP;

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

	if (textures_enabled) {
		// set to zero before accumulation
		albedo_height = vec4(0.);
		normal_rough = vec4(0.);
		normal_map_depth = 0.;
		ao = 0.;
		float total_weight = 0.;
		float sharpness = fma(56., blend_sharpness, 8.);

		// Get index control data
		// 1 - 4 lookups
		uvec4 control = uvec4(
			sample_control(index[0]), sample_control(index[1]),
			sample_control(index[2]), sample_control(index[3]));

		{
			// Auto blend calculation
			float auto_blend = clamp(fma(auto_slope * 2.0, (v_normal.y - 1.0), 1.0)
				- auto_height_reduction * 0.01 * v_vertex.y, 0.0, 1.0);
			// Enable Autoshader if outside regions or painted in regions, otherwise manual painted
			uvec4 is_auto = (control & uvec4(0x1u)) |
				uvec4(lessThan(ivec4(index[0].z, index[1].z, index[2].z, index[3].z), ivec4(0)));
			uint u_auto =
				((uint(auto_base_texture) & 0x1Fu) << 27u) |
				((uint(auto_overlay_texture) & 0x1Fu) << 22u) |
				((uint(fma(auto_blend, 255.0 , 0.5)) & 0xFFu) << 14u);
			control = control * (1u - is_auto) + u_auto * is_auto;
		}


		// Texture weights
		// Vectorised Deocode of all texture IDs, then swizzle to per index mapping.
		ivec4 t_id[2] = {ivec4(control >> uvec4(27u) & uvec4(0x1Fu)),
			ivec4(control >> uvec4(22u) & uvec4(0x1Fu))};
		ivec2 texture_ids[4] = ivec2[4](
			ivec2(t_id[0].x, t_id[1].x),
			ivec2(t_id[0].y, t_id[1].y),
			ivec2(t_id[0].z, t_id[1].z),
			ivec2(t_id[0].w, t_id[1].w));

		// interpolated weights.
		vec4 weights_id_1 = vec4(control >> uvec4(14u) & uvec4(0xFFu)) * DIV_255 * weights;
		vec4 weights_id_0 = weights - weights_id_1;
		vec2 t_weights[4] = {vec2(0), vec2(0), vec2(0), vec2(0)};
		for (int i = 0; i < 4; i++) {
				vec2 w_0 = vec2(weights_id_0[i]);
				vec2 w_1 = vec2(weights_id_1[i]);
				ivec2 id_0 = texture_ids[i].xx;
				ivec2 id_1 = texture_ids[i].yy;
				t_weights[0] += fma(w_0, vec2(equal(texture_ids[0], id_0)), w_1 * vec2(equal(texture_ids[0], id_1)));
				t_weights[1] += fma(w_0, vec2(equal(texture_ids[1], id_0)), w_1 * vec2(equal(texture_ids[1], id_1)));
				t_weights[2] += fma(w_0, vec2(equal(texture_ids[2], id_0)), w_1 * vec2(equal(texture_ids[2], id_1)));
				t_weights[3] += fma(w_0, vec2(equal(texture_ids[3], id_0)), w_1 * vec2(equal(texture_ids[3], id_1)));
		}


		// Process control data to determine each texture ID present, so that only
		// a single sample will be needed later, as all id are contiguous when features
		// like detiling, scale, rotation, and projection are not present.
		// 2 to 16 lookups
		uint id_read = 0u; // 1 bit per possible ID
		// world normal adjustment requires acess to previous id during next iteration
		vec4 nrm = vec4(0.0, 1.0, 0.0, 1.0);

		vec2 world_uv = v_vertex.xz;
		for (int i = 0; i < 4; i++) {
			for (int t = 0; t < 2; t++) {
				int id = texture_ids[i][t];
				uint mask = 1u << uint(id);
				if ((id_read & mask) == 0u) {
					// Set this id bit
					id_read |= mask;
					float id_w = t_weights[i][t];
					float id_scale = _texture_uv_scale_array[id] * 0.5;
					vec2 id_uv = fma(world_uv, vec2(id_scale), vec2(0.5));
					vec4 i_dd = base_dd * id_scale;
					vec4 alb = textureGrad(_texture_array_albedo, vec3(id_uv, float(id)), i_dd.xy, i_dd.zw);
					float world_normal = clamp(fma(TBN[0], vec3(nrm.x), fma(TBN[1], vec3(nrm.z), v_normal * vec3(nrm.y))).y, 0., 1.);
					nrm = textureGrad(_texture_array_normal, vec3(id_uv, float(id)), i_dd.xy, i_dd.zw);
					alb.rgb *= _texture_color_array[id].rgb;
					nrm.a = clamp(nrm.a + _texture_roughness_mod_array[id], 0., 1.);
					// Unpack normal map for blending.
					nrm.xyz = fma(nrm.xzy, vec3(2.0), vec3(-1.0));
					float id_ao = length(nrm.xyz) * 2.0 - 1.0;
					id_ao = mix(id_ao * id_ao * _texture_ao_strength_array[id] + 1.0 - _texture_ao_strength_array[id], 1.0, alb.a * alb.a);
					// height weight modifier.
					float id_weight = exp2(sharpness * log2(id_w + alb.a * world_normal));
					albedo_height += alb * id_weight;
					normal_rough += nrm * id_weight;
					normal_map_depth += _texture_normal_depth_array[id] * id_weight;
					ao_affect += _texture_ao_affect_array[id] * id_weight;
					ao += id_ao * id_weight;
					total_weight += id_weight;
				}
			}
		}
		// normalize accumulated values back to 0.0 - 1.0 range.
		float weight_inv = 1.0 / max(total_weight, 1e-8);
		albedo_height *= weight_inv;
		normal_rough *= weight_inv;
		normal_map_depth *= weight_inv;
		ao_affect *= weight_inv;
		ao *= weight_inv;
	}

	// V2 always disabled native macro variation; preserve its identity multiplier.
	vec3 macrov = vec3(1.0);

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


	// Explicit preview only; existing control maps and procedural mode remain intact.
	vec2 tf_uv = v_vertex.xz;
	vec2 tf_dx = dFdx(tf_uv);
	vec2 tf_dy = dFdy(tf_uv);
	vec3 tf_dpdx = dFdx(v_vertex);
	vec3 tf_dpdy = dFdy(v_vertex);
	int tf_slot = tf_pbr_preview_slot;
	int tf_overlay = -1;
	float tf_blend = 0.0;
	// Only explicit manual cells switch from the original procedural surface.
	if (tf_slot < 0 && tf_control_paint_enabled && tf_active_material_count > 0) {
		ivec3 tf_coord = get_index_coord(v_vertex.xz * _vertex_density);
		if (tf_coord.z >= 0 && tf_coord.z < MAX_REGIONS) {
			uint tf_control = sample_control(tf_coord);
			if (!DECODE_AUTO(tf_control) && !DECODE_HOLE(tf_control)) {
				int tf_id = DECODE_BASE(tf_control);
				if (tf_id >= 0 && tf_id < tf_active_material_count) {
					tf_slot = tf_id;
					if (tf_height_blend_enabled) {
						tf_overlay = int((tf_control >> 22u) & 31u);
						tf_blend = DECODE_BLEND(tf_control);
					}
				}
			}
		}
	}
	if (tf_blend >= 1.0 && tf_overlay >= 0 && tf_overlay < tf_active_material_count) {
		tf_slot = tf_overlay;
		tf_overlay = -1;
	}
	bool tf_has_pbr = tf_slot >= 0 && tf_slot < tf_active_material_count && tf_slot < 32;
	// Terrain3D injection contract: preserve all upstream fragment locals and outputs.
	{

	vec3 wn = normalize(v_normal);
	vec3 p = v_vertex;
	float steep = smoothstep(0.18, 0.58, 1.0 - abs(wn.y));
	float low = 1.0 - smoothstep(1.0, 8.0, p.y);
	float high = smoothstep(34.0, 85.0, p.y);
	float variation = 0.5 + 0.25*sin(p.x*0.073 + p.z*0.026) + 0.25*sin(p.z*0.119-p.x*0.032);
	float meadow = smoothstep(0.25, 0.65, variation) * (1.0-low) * (1.0-high) * (1.0-steep);
	vec2 world_uv = p.xz;
	float sand_weight = low*(1.0-steep);
	float rock_weight = max(steep,high*0.58);
	// Derivatives evaluated in uniform flow, before any fragment-varying branch.
	vec2 dx = dFdx(world_uv);
	vec2 dy = dFdy(world_uv);
	vec3 base;
	if (tf_exact_pbr_skip && tf_has_pbr) {
		// All procedural color/roughness outputs are replaced by the PBR path below.
		base = vec3(0.0);
	} else if (!far_exact_texture_skip) {
		vec3 soil = textureGrad(soil_tex, world_uv / 2.6, dx / 2.6, dy / 2.6).rgb;
		vec3 grass = textureGrad(grass_tex, world_uv / 3.1, dx / 3.1, dy / 3.1).rgb;
		vec3 sand = textureGrad(sand_tex, world_uv / 1.8, dx / 1.8, dy / 1.8).rgb;
		vec3 rock = textureGrad(rock_tex, world_uv / 5.0, dx / 5.0, dy / 5.0).rgb;
		base = mix(soil, grass, meadow);
		base = mix(base,sand,low*(1.0-steep));
		base = mix(base,rock,max(steep,high*0.58));
	} else if (distance(p.xz, v_camera_pos.xz) >= far_texture_skip_start_m) {
		// Skip only mathematically zero-contribution inputs, never approximate weights.
		// Explicit gradients preserve the mip footprint in non-uniform control flow.
		if (rock_weight >= 1.0) {
			base = textureGrad(rock_tex, world_uv / 5.0, dx / 5.0, dy / 5.0).rgb;
		} else {
			if (sand_weight >= 1.0) {
				base = textureGrad(sand_tex, world_uv / 1.8, dx / 1.8, dy / 1.8).rgb;
			} else {
				if (meadow <= 0.0) {
					base = textureGrad(soil_tex, world_uv / 2.6, dx / 2.6, dy / 2.6).rgb;
				} else if (meadow >= 1.0) {
					base = textureGrad(grass_tex, world_uv / 3.1, dx / 3.1, dy / 3.1).rgb;
				} else {
					vec3 soil = textureGrad(soil_tex, world_uv / 2.6, dx / 2.6, dy / 2.6).rgb;
					vec3 grass = textureGrad(grass_tex, world_uv / 3.1, dx / 3.1, dy / 3.1).rgb;
					base = mix(soil, grass, meadow);
				}
				if (sand_weight > 0.0) {
					vec3 sand = textureGrad(sand_tex, world_uv / 1.8, dx / 1.8, dy / 1.8).rgb;
					base = mix(base, sand, sand_weight);
				}
			}
			if (rock_weight > 0.0) {
				vec3 rock = textureGrad(rock_tex, world_uv / 5.0, dx / 5.0, dy / 5.0).rgb;
				base = mix(base, rock, rock_weight);
			}
		}
	} else {
		// Reference path uses explicit gradients too, so the distance branch does
		// not invalidate implicit derivatives at its boundary.
		vec3 soil = textureGrad(soil_tex, world_uv / 2.6, dx / 2.6, dy / 2.6).rgb;
		vec3 grass = textureGrad(grass_tex, world_uv / 3.1, dx / 3.1, dy / 3.1).rgb;
		vec3 sand = textureGrad(sand_tex, world_uv / 1.8, dx / 1.8, dy / 1.8).rgb;
		vec3 rock = textureGrad(rock_tex, world_uv / 5.0, dx / 5.0, dy / 5.0).rgb;
		base = mix(soil, grass, meadow);
		base = mix(base,sand,sand_weight);
		base = mix(base,rock,rock_weight);
	}
	ALBEDO = base * mix(0.82,1.12,variation);
	ROUGHNESS = 0.88;
	SPECULAR = 0.14;

	}
	NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	NORMAL_MAP_DEPTH = 0.0;
	AO = 1.0;
	AO_LIGHT_AFFECT = 0.0;
	if (tf_slot >= 0 && tf_slot < tf_active_material_count && tf_slot < 32) {
		int id = tf_slot;
		float uv_scale = _texture_uv_scale_array[id]*0.5;
		vec2 material_uv = tf_uv*uv_scale;
		vec2 grad_x = tf_dx*uv_scale;
		vec2 grad_y = tf_dy*uv_scale;
		vec4 ah = textureGrad(_texture_array_albedo, vec3(material_uv,float(id)),grad_x,grad_y);
		// Single bounded parallax offset, NOT geometry displacement.
		// TBN uses +X/-Z on a flat surface; our world UV is +X/+Z.
		vec3 geo_n = normalize(v_normal);
		float side_mix = tf_triplanar_enabled ? smoothstep(0.15,0.55,1.0-abs(geo_n.y)) : 0.0;
		float relief_effect = tf_pbr_relief;
		if (tf_relief_footprint_fade) {
			float footprint = max(length(grad_x),length(grad_y))*1024.0;
			float far_weight = smoothstep(tf_relief_far_start,tf_relief_far_start+24.0,distance(v_vertex,v_camera_pos));
			relief_effect *= 1.0-far_weight*smoothstep(4.0,16.0,footprint);
		}
		if (relief_effect > 0.0 && tf_pbr_debug_channel == 0 && side_mix < 1.0) {
			vec3 world_view = normalize((INV_VIEW_MATRIX * vec4(VIEW,0.0)).xyz);
			vec3 tangent_view = transpose(TBN)*world_view;
			vec2 shift = vec2(tangent_view.x,-tangent_view.y)/max(abs(tangent_view.z),0.35);
			material_uv += clamp(shift*(ah.a-0.5)*relief_effect*(1.0-side_mix),vec2(-0.05),vec2(0.05));
			ah = textureGrad(_texture_array_albedo, vec3(material_uv,float(id)),grad_x,grad_y);
		}
		vec4 nr = textureGrad(_texture_array_normal, vec3(material_uv,float(id)),grad_x,grad_y);
		ALBEDO = ah.rgb;
		ROUGHNESS = clamp(nr.a+_texture_roughness_mod_array[id],0.0,1.0);
		SPECULAR = 0.5;
		// Decode XY explicitly, reconstruct positive Z as Godot normal maps expect.
		vec2 xy = nr.rg*2.0-1.0;
		xy *= inversesqrt(max(1.0,dot(xy,xy)));
		vec3 n = vec3(xy,sqrt(max(0.0,1.0-dot(xy,xy))));
		// Slope-gated planar projections: flat terrain retains the exact old path.
		// Project normal perturbations into the common world-space frame.
		if (side_mix > 0.0) {
			vec2 weights_side = pow(abs(geo_n.xz),vec2(4.0));
			weights_side /= max(weights_side.x+weights_side.y,0.000001);
			float sx = geo_n.x < 0.0 ? -1.0 : 1.0;
			float sz = geo_n.z < 0.0 ? -1.0 : 1.0;
			vec2 ux = vec2(-sx*v_vertex.z,v_vertex.y)*uv_scale;
			vec2 uz = vec2(sz*v_vertex.x,v_vertex.y)*uv_scale;
			vec2 xdx = vec2(-sx*tf_dpdx.z,tf_dpdx.y)*uv_scale;
			vec2 xdy = vec2(-sx*tf_dpdy.z,tf_dpdy.y)*uv_scale;
			vec2 zdx = vec2(sz*tf_dpdx.x,tf_dpdx.y)*uv_scale;
			vec2 zdy = vec2(sz*tf_dpdy.x,tf_dpdy.y)*uv_scale;
			vec4 side_ah = vec4(0.0);
			vec4 side_nr = vec4(0.0);
			vec3 detail = vec3(0.0);
			if (weights_side.x > 0.0) {
				vec4 a = textureGrad(_texture_array_albedo,vec3(ux,float(id)),xdx,xdy);
				vec4 r = textureGrad(_texture_array_normal,vec3(ux,float(id)),xdx,xdy);
				side_ah += a*weights_side.x;
				side_nr += r*weights_side.x;
				vec2 q = r.rg*2.0-1.0;
				detail += vec3(0.0,q.y,-sx*q.x)*weights_side.x;
			}
			if (weights_side.y > 0.0) {
				vec4 a = textureGrad(_texture_array_albedo,vec3(uz,float(id)),zdx,zdy);
				vec4 r = textureGrad(_texture_array_normal,vec3(uz,float(id)),zdx,zdy);
				side_ah += a*weights_side.y;
				side_nr += r*weights_side.y;
				vec2 q = r.rg*2.0-1.0;
				detail += vec3(sz*q.x,q.y,0.0)*weights_side.y;
			}
			ah = mix(ah,side_ah,side_mix);
			nr = mix(nr,side_nr,side_mix);
			vec3 world_detail = mix(TBN[0]*n.x+TBN[1]*n.y,detail,side_mix);
			world_detail -= geo_n*dot(world_detail,geo_n);
			vec3 world_n = normalize(geo_n+world_detail);
			n = normalize(transpose(TBN)*world_n);
			ALBEDO = ah.rgb;
			ROUGHNESS = clamp(nr.a+_texture_roughness_mod_array[id],0.0,1.0);
		}
		float normal_depth = _texture_normal_depth_array[id];
		if (tf_overlay >= 0 && tf_overlay < tf_active_material_count && tf_overlay < 32 && tf_overlay != id && tf_blend > 0.0) {
			float os = _texture_uv_scale_array[tf_overlay]*0.5;
			vec2 ouv = tf_uv*os;
			vec2 odx = tf_dx*os;
			vec2 ody = tf_dy*os;
			vec4 oa = textureGrad(_texture_array_albedo,vec3(ouv,float(tf_overlay)),odx,ody);
			float oe = tf_pbr_relief;
			if (tf_relief_footprint_fade) {
				float fp = max(length(odx),length(ody))*1024.0;
				float fw = smoothstep(tf_relief_far_start,tf_relief_far_start+24.0,distance(v_vertex,v_camera_pos));
				oe *= 1.0-fw*smoothstep(4.0,16.0,fp);
			}
			if (oe > 0.0 && tf_pbr_debug_channel == 0 && side_mix < 1.0) {
				vec3 tv = transpose(TBN)*normalize((INV_VIEW_MATRIX*vec4(VIEW,0.0)).xyz);
				vec2 shift = vec2(tv.x,-tv.y)/max(abs(tv.z),0.35);
				ouv += clamp(shift*(oa.a-0.5)*oe*(1.0-side_mix),vec2(-0.05),vec2(0.05));
				oa = textureGrad(_texture_array_albedo,vec3(ouv,float(tf_overlay)),odx,ody);
			}
			vec4 onr = textureGrad(_texture_array_normal,vec3(ouv,float(tf_overlay)),odx,ody);
			vec2 oxy = onr.rg*2.0-1.0;
			oxy *= inversesqrt(max(1.0,dot(oxy,oxy)));
			vec3 on = vec3(oxy,sqrt(max(0.0,1.0-dot(oxy,oxy))));
			if (side_mix > 0.0) {
				vec2 sw = pow(abs(geo_n.xz),vec2(4.0));
				sw /= max(sw.x+sw.y,0.000001);
				float sx = geo_n.x < 0.0 ? -1.0 : 1.0;
				float sz = geo_n.z < 0.0 ? -1.0 : 1.0;
				vec4 sa = vec4(0.0);
				vec4 sn = vec4(0.0);
				vec3 detail = vec3(0.0);
				if (sw.x > 0.0) {
					vec2 uv = vec2(-sx*v_vertex.z,v_vertex.y)*os;
					vec2 dx = vec2(-sx*tf_dpdx.z,tf_dpdx.y)*os;
					vec2 dy = vec2(-sx*tf_dpdy.z,tf_dpdy.y)*os;
					vec4 a = textureGrad(_texture_array_albedo,vec3(uv,float(tf_overlay)),dx,dy);
					vec4 r = textureGrad(_texture_array_normal,vec3(uv,float(tf_overlay)),dx,dy);
					sa += a*sw.x; sn += r*sw.x;
					vec2 q = r.rg*2.0-1.0;
					detail += vec3(0.0,q.y,-sx*q.x)*sw.x;
				}
				if (sw.y > 0.0) {
					vec2 uv = vec2(sz*v_vertex.x,v_vertex.y)*os;
					vec2 dx = vec2(sz*tf_dpdx.x,tf_dpdx.y)*os;
					vec2 dy = vec2(sz*tf_dpdy.x,tf_dpdy.y)*os;
					vec4 a = textureGrad(_texture_array_albedo,vec3(uv,float(tf_overlay)),dx,dy);
					vec4 r = textureGrad(_texture_array_normal,vec3(uv,float(tf_overlay)),dx,dy);
					sa += a*sw.y; sn += r*sw.y;
					vec2 q = r.rg*2.0-1.0;
					detail += vec3(sz*q.x,q.y,0.0)*sw.y;
				}
				oa = mix(oa,sa,side_mix);
				onr = mix(onr,sn,side_mix);
				vec3 d = mix(TBN[0]*on.x+TBN[1]*on.y,detail,side_mix);
				d -= geo_n*dot(d,geo_n);
				on = normalize(transpose(TBN)*normalize(geo_n+d));
			}
			float weight = clamp(tf_blend+(oa.a-ah.a)*tf_height_blend_strength*tf_blend*(1.0-tf_blend),0.0,1.0);
			ah = mix(ah,oa,weight);
			nr = mix(nr,onr,weight);
			n = normalize(mix(n,on,weight));
			normal_depth = mix(normal_depth,_texture_normal_depth_array[tf_overlay],weight);
			ALBEDO = ah.rgb;
			ROUGHNESS = mix(ROUGHNESS,clamp(onr.a+_texture_roughness_mod_array[tf_overlay],0.0,1.0),weight);
		}
		NORMAL_MAP = n*0.5+0.5;
		NORMAL_MAP_DEPTH = normal_depth;
		// Diagnostic views use emission and zero albedo: independent of editor lighting.
		if (tf_pbr_debug_channel > 0) {
			vec3 debug_value = ah.rgb;
			if (tf_pbr_debug_channel == 2) { debug_value = nr.rgb; }
			if (tf_pbr_debug_channel == 3) { debug_value = vec3(ROUGHNESS); }
			if (tf_pbr_debug_channel == 4) { debug_value = vec3(ah.a); }
			ALBEDO = vec3(0.0);
			EMISSION = debug_value;
			SPECULAR = 0.0;
			NORMAL_MAP_DEPTH = 0.0;
		}
	}
}
