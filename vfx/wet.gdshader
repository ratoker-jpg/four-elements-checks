shader_type spatial;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable;
#include "res://vfx/coat.gdshaderinc"
instance uniform float wetness : instance_index(2);
varying float height;
varying float up;
void vertex(){
 height=(MODEL_MATRIX*vec4(VERTEX,0.)).y;
 up=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz).y;
}
void fragment(){
 float w=wetness*(1.-smoothstep(.31,.77,height));
 vec3 c=texture(paint,UV).rgb;
 vec2 laid;
 c=side_coat(c,up,laid);
 ALBEDO=c*mix(vec3(1.),vec3(.44,.55,.61),w);
 METALLIC=.1*(1.-laid.y);
 SPECULAR=mix(.5,.08,laid.y);
 ROUGHNESS=.75-.51*w;
}
