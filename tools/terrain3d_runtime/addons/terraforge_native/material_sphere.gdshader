shader_type spatial;
uniform sampler2D packed_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D packed_n : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D map_normal : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_roughness : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_height : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_ao : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_metallic : filter_linear_mipmap, repeat_enable;
uniform sampler2D map_detail : source_color, filter_linear_mipmap, repeat_enable;
uniform bool custom_albedo=false;
uniform bool custom_normal=false;
uniform bool custom_roughness=false;
uniform bool custom_height=false;
uniform bool custom_ao=false;
uniform bool custom_metallic=false;
uniform bool custom_detail=false;
uniform bool use_albedo=true;
uniform bool use_normal=true;
uniform bool use_roughness=true;
uniform bool use_height=true;
uniform bool use_ao=false;
uniform bool use_metallic=false;
uniform bool use_detail=false;
uniform float tiling=1.0;
uniform float angle=0.0;
uniform vec2 offset=vec2(0.0);
uniform vec4 tint : source_color=vec4(1.0);
uniform float normal_strength=1.0;
uniform bool flip_green=false;
uniform float rough_offset=0.0;
uniform float rough_multiplier=1.0;
uniform float height_strength : hint_range(0.0,0.20,0.005)=0.035;
uniform bool invert_height=false;
uniform float ao_strength=1.0;
uniform float metallic_strength=0.0;
uniform float detail_strength=0.0;
uniform float detail_tiling=4.0;
uniform int channel=0;
void fragment(){
 float c=cos(angle),s=sin(angle);
 vec2 uv=mat2(vec2(c,s),vec2(-s,c))*(UV-vec2(.5))*tiling+vec2(.5)+offset;
 vec2 dx=dFdx(uv),dy=dFdy(uv);
 vec4 a=textureGrad(packed_a,uv,dx,dy);
 float h=custom_height?textureGrad(map_height,uv,dx,dy).r:a.a;
 h=invert_height?1.0-h:h;
 if(use_height && height_strength>0.0 && channel==0){
  vec3 tv=vec3(dot(VIEW,TANGENT),dot(VIEW,BINORMAL),dot(VIEW,NORMAL));
  float limit=max(.05,height_strength*.75);
  uv+=clamp(tv.xy/max(abs(tv.z),.35)*(h-.5)*height_strength,vec2(-limit),vec2(limit));
  a=textureGrad(packed_a,uv,dx,dy);
 }
 vec4 nr=textureGrad(packed_n,uv,dx,dy);
 vec3 color=use_albedo?(custom_albedo?textureGrad(map_albedo,uv,dx,dy).rgb:a.rgb)*tint.rgb:vec3(.5);
 vec2 xy=(custom_normal?textureGrad(map_normal,uv,dx,dy).rg:nr.rg)*2.0-1.0;
 if(flip_green){xy.y=-xy.y;}
 xy*=inversesqrt(max(1.0,dot(xy,xy)));
 vec3 n=vec3(xy,sqrt(max(0.0,1.0-dot(xy,xy))));
 float rough=use_roughness?clamp((custom_roughness?textureGrad(map_roughness,uv,dx,dy).r:nr.a)*rough_multiplier+rough_offset,0.0,1.0):.5;
 float ao=use_ao&&custom_ao?mix(1.0,textureGrad(map_ao,uv,dx,dy).r,ao_strength):1.0;
 float metal=use_metallic?(custom_metallic?textureGrad(map_metallic,uv,dx,dy).r:1.0)*metallic_strength:0.0;
 if(use_detail && detail_strength>0.0){
  vec3 d=custom_detail?textureGrad(map_detail,uv*detail_tiling,dx*detail_tiling,dy*detail_tiling).rgb:textureGrad(packed_a,uv*detail_tiling,dx*detail_tiling,dy*detail_tiling).rgb;
  color=clamp(color*(vec3(1.0)+(d-vec3(.5))*detail_strength),vec3(0.0),vec3(1.0));
 }
 ALBEDO=color; NORMAL_MAP=use_normal?n*.5+.5:vec3(.5,.5,1.0); NORMAL_MAP_DEPTH=use_normal?normal_strength:0.0;
 ROUGHNESS=rough; METALLIC=metal; AO=ao; AO_LIGHT_AFFECT=.5;
 if(channel>0){
  vec3 v=color;
  if(channel==2){v=NORMAL_MAP;}
  if(channel==3){v=vec3(rough);}
  if(channel==4){v=vec3(use_height?h:.5);}
  if(channel==5){v=vec3(ao);}
  if(channel==6){v=vec3(metal);}
  ALBEDO=vec3(0.0); EMISSION=v; SPECULAR=0.0; METALLIC=0.0; NORMAL_MAP_DEPTH=0.0;
 }
}
