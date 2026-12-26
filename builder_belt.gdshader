shader_type spatial;
instance uniform float wetness : instance_index(2);
uniform float travel;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
const float half_loop=2.34+0.31*PI;
vec3 path(float t){
 t=mod(t,2.0*half_loop);
 bool upper=t>=half_loop;
 float d=upper?t-half_loop:t;
 float a=max(0.,(d-2.34)/.31);
 vec2 p=vec2(min(d,2.34)-1.17+.31*sin(a),-.31*cos(a));
 return upper?vec3(-p,a+PI):vec3(p,a);
}
void vertex(){
 float rest=round(UV.x*20./half_loop)*half_loop*.05;
 vec3 a=path(rest), b=path(rest+travel);
 float c=cos(b.z-a.z),s=sin(b.z-a.z);
 mat2 rot=mat2(vec2(c,s),vec2(-s,c));
 VERTEX.zy=b.xy+rot*(VERTEX.zy-a.xy);
 NORMAL.zy=rot*NORMAL.zy;
}
void fragment(){
 ALBEDO=texture(atlas,UV2).rgb;
 EMISSION=ALBEDO*vec3(.19,.16,.12);
 ALBEDO*=1.-.44*wetness;
 ROUGHNESS=.72-.38*wetness;
}

