shader_type spatial;
// The coat of a tank (wet.gdshader) with the drawing of a perk over it: same draw, same mesh. Paint: tools/skins/paint.py, rules: rts/perk_parts.gd
global uniform float sky_night;
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D skin : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D trait : filter_linear_mipmap, repeat_enable;      // glow under .5, shine of metal over it; lies over the colour of the side; two slopes of the surface
uniform vec3 team : source_color = vec3(1.);
uniform float gun = 0.;
instance uniform float wetness : instance_index(2);
varying float height;
varying float up;
varying float on;          // this face carries some of the drawing
varying vec4 own;          // normal of the face in the frame of the tank; w: which side of it. The drawing is kept for the right half, the left one is its mirror
void vertex(){
 height=(MODEL_MATRIX*vec4(VERTEX,0.)).y;
 up=normalize((MODEL_MATRIX*vec4(NORMAL,0.)).xyz).y;
 own=vec4(NORMAL,VERTEX.x);
 on=UV2.x;
}
void fragment(){
 float w=wetness*(1.-smoothstep(.31,.77,height));
 vec3 c=texture(paint,UV).rgb;
 float top=max(c.r,max(c.g,c.b));
 float low=min(c.r,min(c.g,c.b));
 float grey=1.-smoothstep(.35,.6,(top-low)/max(top,.001));
 float light=smoothstep(.10,.34,top);
 vec3 wash=team*(.25+.85*top);
 c=mix(c,wash,light*mix(.75,grey*mix(.52,.24,gun)*mix(.75,1.,smoothstep(.2,.8,up)),grey));
 vec2 dx=dFdx(UV);
 vec2 dy=dFdy(UV);
 vec4 s=vec4(0.);
 if(on>.001) s=textureGrad(skin,UV,dx,dy);
 METALLIC=.1;
 ROUGHNESS=.75;
 // where nothing is drawn it is the plain coat and costs no more
 if(s.a>.004){
  vec4 k=textureGrad(trait,UV,dx,dy);
  float shine=clamp(k.r*2.-1.,0.,1.);
  // panels of the side's colour stay as they are, seams and bolts of the old drawing stay readable
  float a=s.a*mix(grey,1.,k.g);
  c=mix(c,s.rgb*mix(1.,clamp(top*1.45,.30,1.15),mix(.45,.12,k.g)),a);
  c*=1.+.55*sky_night*shine*a;      // bare metal takes the light of the moon better than paint
  vec2 slope=(k.ba-.5)*3.2*a;
  vec3 along=normalize(vec3(0.,-own.z,abs(own.y)+.001));      // ways of the drawing on this face: along the tank and across it
  vec3 n=own.xyz-cross(own.xyz,along)*slope.x*sign(own.w)-along*slope.y;
  NORMAL=normalize((VIEW_MATRIX*(MODEL_MATRIX*vec4(n,0.))).xyz);
  EMISSION=s.rgb*clamp(.98-k.r*2.,0.,1.)*1.3*a*(1.+.25*sky_night);
  METALLIC=mix(.1,.22,shine*a);
  ROUGHNESS=mix(.75,.38,shine*a);
 }
 ALBEDO=c*mix(vec3(1.),vec3(.44,.55,.61),w);
 ROUGHNESS-=.40*w;
}
