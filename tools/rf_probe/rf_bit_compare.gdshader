shader_type canvas_item;
render_mode unshaded;
uniform highp sampler2DArray direct_data : filter_nearest, repeat_disable;
uniform highp sampler2DArray packed_data : filter_nearest, repeat_disable;
uniform int layer = 0;
uniform bool negative_control = false;
void fragment() {
 ivec2 xy=clamp(ivec2(UV*16.0),ivec2(0),ivec2(15));
 ivec3 p=ivec3(xy,layer);
 uint direct_word=floatBitsToUint(texelFetch(direct_data,p,0).r);
 uvec4 q=uvec4(round(clamp(texelFetch(packed_data,p,0),vec4(0.0),vec4(1.0))*255.0));
 uint packed_word=q.r | (q.g<<8u) | (q.b<<16u) | (q.a<<24u);
 if (negative_control && xy==ivec2(8,8)) { packed_word ^= 1u; }
 COLOR=direct_word==packed_word ? vec4(0.0,1.0,0.0,1.0) : vec4(1.0,0.0,0.0,1.0);
}
