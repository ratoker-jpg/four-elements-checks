shader_type spatial;
// Our own tanks (blender/own). The colour of the side and the light answer as in enamel.gdshader (harvester, builder);
// steel answers with a cold gleam, rubber with none. The parts move here, see Tank.MOVES.
#include "res://vfx/own_life.gdshaderinc"
global uniform vec3 sky_fill;
global uniform float sky_night;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;  // alpha: .12 colour of the side, .56 paint, 1 lamp
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;               // relief, relief, shade, metal
uniform vec3 team : source_color = vec3(.1,.8,.2);
uniform float gun = 0.;
uniform vec4 moves[24];           // kind, pivot
instance uniform vec2 belt_phase : instance_index(1);
instance uniform float wetness : instance_index(2);
instance uniform vec4 life : instance_index(3);     // hull: roughness, clock; gun: tilt, recoil, lean of the aerial
varying float height;
varying float steel;
void vertex(){
	vec3 v=VERTEX;
	vec3 n=NORMAL;
	vec3 t=TANGENT;
	own_move(moves[int(UV2.x+.5)],UV2.y>.5,gun,belt_phase,life,MODEL_MATRIX,COLOR.g,TIME*11.,v,n,t);
	VERTEX=v;
	NORMAL=n;
	TANGENT=t;
	height=(MODEL_MATRIX*vec4(v,0.)).y;
}
void fragment(){
	vec4 texel=texture(paint,UV);
	vec4 form=texture(relief,UV);
	float lamp=smoothstep(.72,.92,texel.a);
	float side=1.-smoothstep(.22,.44,texel.a);
	float tone=texel.g*3.25;                                             // 1 on clean paint (.27 to .34 on the sheet), less in joints, more on bare edges
	vec3 coat=mix(team*min(pow(tone,1.5)*1.02,.83),vec3(.86,.88,.84),smoothstep(1.16,1.62,tone)*.6);
	float light=smoothstep(.30,.62,texel.r)*(1.-form.a);
	vec3 sheet=mix(texel.rgb*mix(1.18,1.42,light),coat,side);
	sheet*=gun>.5?mix(1.02,1.14,smoothstep(.0,.42,height)):mix(.60,1.02,smoothstep(.05,.62,height));     // the top lighter, the bottom darker
	float shade=mix(.42,1.,form.b);
	NORMAL_MAP=vec3(form.rg,1.);
	ALBEDO=sheet*mix(vec3(.84,.83,.75),vec3(.76,.74,.69),side)*(1.-lamp);
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 sky=vec3(.60,.57,.52)*sky_fill*form.a*(.05+.42*rim)*shade;       // bare steel stays warm and dark, only its gleam is cold
	EMISSION=mix(sheet*mix(vec3(.38,.36,.31),vec3(.50),side)*shade*sky_fill+sky,mix(texel.rgb,team*1.15+.12,smoothstep(.88,.97,texel.b))*mix(.75,2.6,sky_night),lamp);      // white on the sheet: a light of the side
	float damp=wetness*(1.-smoothstep(.31,.77,height));
	ALBEDO*=1.-.44*damp;
	EMISSION*=1.-.48*damp;
	steel=form.a;
	ROUGHNESS=mix(.74,.36,form.a)-.30*damp;
	SPECULAR=.1;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.92,vec3(.70,.71,.72))*ATTENUATION;
	float h=max(dot(NORMAL,normalize(LIGHT+VIEW)),0.);
	vec3 sun=min(LIGHT_COLOR/PI,vec3(1.))*ATTENUATION*step(.001,cosine);
	SPECULAR_LIGHT+=sun*(steel*(vec3(.68,.71,.76)*pow(h,38.)*.72+vec3(.50,.50,.50)*pow(h,7.)*.12)+(1.-steel)*pow(h,16.)*.05);
}
