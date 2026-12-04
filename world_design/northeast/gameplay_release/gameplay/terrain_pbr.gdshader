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
uniform vec2 _texture_detile_array[32];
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
			ivec3 coord_a = v_region;
			ivec3 coord_b = get_index_coord(end_pos);
			ivec3 coord_ua = stock_neighbor(coord_a,start_pos,ivec2(1,0));
			ivec3 coord_ub = stock_neighbor(coord_b,end_pos,ivec2(1,0));
			ivec3 coord_va = stock_neighbor(coord_a,start_pos,ivec2(0,1));
			ivec3 coord_vb = stock_neighbor(coord_b,end_pos,ivec2(0,1));
			h = mix(stock_height_fetch( coord_a, 0).r, stock_height_fetch( coord_b, 0).r, vertex_lerp);
			u = mix(stock_height_fetch( coord_ua, 0).r, stock_height_fetch( coord_ub, 0).r, vertex_lerp);
			v = mix(stock_height_fetch( coord_va, 0).r, stock_height_fetch( coord_vb, 0).r, vertex_lerp);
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


// V5: Native Terrain3D palettes and control data, no height material or lighting.
// Fixed two most relevant palette IDs per pixel; bilinear control weight reconstruction.
uniform bool ao_preview_enabled = true;
uniform float ao_preview_strength : hint_range(0.0, 0.5) = 0.24;
// V2: AO packed in albedo alpha, no normal fetch in unlit mode.
// Continuous world-space phase; no tile edge resets and no time-dependent noise.
uniform float near_mip_bias : hint_range(-0.6, 0.0) = -0.35;
uniform bool rock_triplanar = true;
uniform bool pbr_enabled = true;
bool is_rock_face(int id) {
    return id==4 || id==6 || id==19 || id==20 || id==21 || id==23 || id==24;
}
vec2 plane_uv(int id, vec2 pos, bool rock) {
    vec2 q=pos*max(_texture_uv_scale_array[id],0.001);
    vec2 dt=_texture_detile_array[id];
    float phase=float(id)*1.731;
    // Wide continuous warp; retain geologic strike rather than rotating each tile.
    vec2 wiggle=vec2(sin(q.y*.47+q.x*.18+phase),sin(q.x*.53-q.y*.16+phase));
    q+=wiggle*dt.y*(rock?.45:1.4);
    float angle=rock?(.19+dt.x*.35):phase+dt.x*.6;
    return rotate_plane(angle)*q+vec2(phase*.27,phase*.13);
}
struct Surface { vec3 rgb; vec3 delta; float rough; float ao; };
Surface blend_surface(Surface a, Surface b, float w) {
    return Surface(mix(a.rgb,b.rgb,w),mix(a.delta,b.delta,w),mix(a.rough,b.rough,w),mix(a.ao,b.ao,w));
}
Surface sample_plane(int id, vec2 p, vec2 dx, vec2 dy, vec3 world_dx, vec3 world_dy, bool rock, float sharp) {
    vec2 uv=plane_uv(id,p,rock);
    vec2 gx=(plane_uv(id,p+dx,rock)-uv)*sharp;
    vec2 gy=(plane_uv(id,p+dy,rock)-uv)*sharp;
    vec4 alb=textureGrad(_texture_array_albedo,vec3(uv,float(id)),gx,gy);
    if(!pbr_enabled){return Surface(alb.rgb*_texture_color_array[id].rgb,vec3(0.0),1.0,1.0);}
    vec4 nr=textureGrad(_texture_array_normal,vec3(uv,float(id)),gx,gy);
    vec3 n=normalize(v_normal);
    float det=gx.x*gy.y-gx.y*gy.x;
    vec3 tu=(world_dx*gy.y-world_dy*gx.y)*sign(det);
    vec3 tv=(world_dy*gx.x-world_dx*gy.x)*sign(det);
    tu-=n*dot(n,tu); tv-=n*dot(n,tv);
    tu/=max(length(tu),1e-6);tv/=max(length(tv),1e-6);
    vec2 xy=(nr.rg*2.0-1.0)*_texture_normal_depth_array[id];
    float rough=clamp(nr.a+_texture_roughness_mod_array[id],id==26?.48:.72,1.0);
    return Surface(alb.rgb*_texture_color_array[id].rgb,tu*xy.x+tv*xy.y,rough,mix(1.0,alb.a,_texture_ao_strength_array[id]));
}
Surface sample_distant(int id, vec3 p, vec3 dx, vec3 dy) {
    vec2 uv=plane_uv(id,p.xz,is_rock_face(id));
    vec4 alb=textureGrad(_texture_array_albedo,vec3(uv,float(id)),dx.xz*_texture_uv_scale_array[id],dy.xz*_texture_uv_scale_array[id]);
    return Surface(alb.rgb*_texture_color_array[id].rgb,vec3(0.0),pbr_enabled?.9:1.0,pbr_enabled?mix(1.0,alb.a,_texture_ao_strength_array[id]):1.0);
}
Surface sample_detailed(int id, vec3 p, vec3 dx, vec3 dy, float d) {
    bool rock=is_rock_face(id);
    float sharp=exp2(near_mip_bias*(1.0-smoothstep(4.0,32.0,d)));
    if(!rock || !rock_triplanar){return sample_plane(id,p.xz,dx.xz,dy.xz,dx,dy,rock,sharp);}
    vec3 weights=normalize(v_normal);
    weights*=weights;
    weights*=weights;
    weights=max(weights-vec3(.025),vec3(0.0));
    weights/=max(weights.x+weights.y+weights.z,1e-6);
    Surface result=Surface(vec3(0),vec3(0),0.0,0.0);
    if(weights.x>0.0){Surface q=sample_plane(id,p.zy,dx.zy,dy.zy,dx,dy,true,sharp);result.rgb+=q.rgb*weights.x;result.delta+=q.delta*weights.x;result.rough+=q.rough*weights.x;result.ao+=q.ao*weights.x;}
    if(weights.y>0.0){Surface q=sample_plane(id,p.xz,dx.xz,dy.xz,dx,dy,true,sharp);result.rgb+=q.rgb*weights.y;result.delta+=q.delta*weights.y;result.rough+=q.rough*weights.y;result.ao+=q.ao*weights.y;}
    if(weights.z>0.0){Surface q=sample_plane(id,p.xy,dx.xy,dy.xy,dx,dy,true,sharp);result.rgb+=q.rgb*weights.z;result.delta+=q.delta*weights.z;result.rough+=q.rough*weights.z;result.ao+=q.ao*weights.z;}
    return result;
}
Surface sample_surface(int id, vec3 p, vec3 dx, vec3 dy, float d) {
    if(d<=140.0){return sample_detailed(id,p,dx,dy,d);}
    if(d>=180.0){return sample_distant(id,p,dx,dy);}
    return blend_surface(sample_detailed(id,p,dx,dy,d),sample_distant(id,p,dx,dy),smoothstep(140.0,180.0,d));
}
void fragment() {
    vec3 dx=dFdxCoarse(v_vertex); vec3 dy=dFdyCoarse(v_vertex);
    Surface surf=Surface(vec3(.32),vec3(0),.9,1.0);
    int count=min(min(textureSize(_texture_array_albedo,0).z,textureSize(_texture_array_normal,0).z),32);
    if(v_vertex.y<=0.0){surf.rgb=vec3(.12,.135,.14);}
    else if(textures_enabled && count>0){
        vec2 ip=floor(UV); vec2 f=fract(UV);
        ivec3 i0=get_index_coord(ip);
        ivec3 i1=stock_neighbor(i0,ip,ivec2(1,0));
        ivec3 i2=stock_neighbor(i0,ip,ivec2(0,1));
        ivec3 i3=stock_neighbor(i0,ip,ivec2(1,1));
        uvec4 controls=floatBitsToUint(vec4(stock_control_fetch(i0,0).r,stock_control_fetch(i1,0).r,stock_control_fetch(i2,0).r,stock_control_fetch(i3,0).r));
        vec4 w=vec4((1.0-f.x)*(1.0-f.y),f.x*(1.0-f.y),(1.0-f.x)*f.y,f.x*f.y);
        float aw=clamp((1.0-v_normal.y)*auto_slope,0.0,1.0);
        uint ac=(uint(clamp(auto_base_texture,0,count-1))<<27u)|(uint(clamp(auto_overlay_texture,0,count-1))<<22u)|(uint(aw*255.0)<<14u);
        for(int i=0;i<4;i++){if(DECODE_AUTO(controls[i])){controls[i]=ac;}}
        ivec4 b=clamp(ivec4(controls>>27u & uvec4(31u)),ivec4(0),ivec4(count-1));
        ivec4 o=clamp(ivec4(controls>>22u & uvec4(31u)),ivec4(0),ivec4(count-1));
        vec4 wo=vec4(controls>>14u & uvec4(255u))*DIV_255*w; vec4 wb=w-wo;
        int a=0; int c=0; float wa=-1.0; float wc=0.0; uint seen=0u;
        if(all(equal(controls,uvec4(controls.x)))) {
            a=b.x; c=o.x; wc=a==c?0.0:float((controls.x>>14u)&255u)*DIV_255; wa=1.0-wc;
            if(wc>wa){int tmp=a;a=c;c=tmp;float ww=wa;wa=wc;wc=ww;}
        } else if(all(equal(b,ivec4(b.x))) && all(equal(o,ivec4(o.x)))) {
            a=b.x; c=o.x; wa=dot(wb,vec4(1.0)); wc=dot(wo,vec4(1.0));
            if(a==c){wa+=wc;wc=0.0;}
            else if(wc>wa){int tmp=a;a=c;c=tmp;float ww=wa;wa=wc;wc=ww;}
        } else {
        for(int i=0;i<4;i++){
            for(int k=0;k<2;k++){
                int id=k==0?b[i]:o[i]; uint bit=1u<<uint(id);
                if((seen&bit)!=0u){continue;} seen|=bit;
                float q=dot(wb,vec4(equal(b,ivec4(id))))+dot(wo,vec4(equal(o,ivec4(id))));
                if(q>wa){wc=max(wa,0.0);c=a;wa=q;a=id;}
                else if(q>wc){wc=q;c=id;}
            }
        }
        }
        float camera_distance=length(v_vertex-v_camera_pos);
        surf=sample_surface(a,v_vertex,dx,dy,camera_distance);
        if(wc>.015 && c!=a){surf=blend_surface(surf,sample_surface(c,v_vertex,dx,dy,camera_distance),wc/max(wa+wc,1e-6));}
        vec2 uv2_local=UV2; vec3 ruv=get_index_uv(uv2_local);
        float mip=log2(max(max(length(dx.xz),length(dy.xz))*_vertex_density,1e-6));
        if(ruv.z>=0.0){surf.rgb*=textureLod(_color_maps,ruv,max(mip,0.0)).rgb;}
    }
    ALBEDO=surf.rgb;
    NORMAL=normalize((VIEW_MATRIX*vec4(normalize(v_normal+surf.delta),0.0)).xyz);
    ROUGHNESS=surf.rough;
    AO=surf.ao;
    AO_LIGHT_AFFECT=.35;
    SPECULAR=pbr_enabled?.28:0.0;
    METALLIC=0.0;
}
