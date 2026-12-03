shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
uniform sampler2D color_ao: source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D normal_rough: hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
void fragment(){
 vec4 al=texture(color_ao,UV);vec4 nr=texture(normal_rough,UV);
 ALBEDO=al.rgb;AO=al.a;AO_LIGHT_AFFECT=.35;
 vec2 xy=nr.rg*2.0-1.0;
 NORMAL_MAP=vec3(nr.rg,sqrt(max(1.0-dot(xy,xy),0.0))*.5+.5);
 NORMAL_MAP_DEPTH=.8;ROUGHNESS=clamp(nr.a,.74,1.0);METALLIC=0.0;SPECULAR=.28;
}
