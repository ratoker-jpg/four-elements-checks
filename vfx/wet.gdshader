shader_type spatial;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 team : source_color = vec3(1.);
uniform float gun = 0.;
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
 float top=max(c.r,max(c.g,c.b));
 float low=min(c.r,min(c.g,c.b));
 float grey=1.-smoothstep(.35,.6,(top-low)/max(top,.001));
 float light=smoothstep(.10,.34,top);
 // own panels of the skin get cleaner, white armour gets the wash
 vec3 wash=team*(.25+.85*top);
 c=mix(c,wash,light*mix(.75,grey*mix(.52,.24,gun)*mix(.75,1.,smoothstep(.2,.8,up)),grey));
 ALBEDO=c*mix(vec3(1.),vec3(.44,.55,.61),w);
 METALLIC=.1;
 ROUGHNESS=.75-.51*w;
}
