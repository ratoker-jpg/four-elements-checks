// Included by building_fine.gdshader and, with MORE, by the storeys of such a house (none yet).
// A building with the maps of blender/fine.py: relief, and paint, metal, rubber and glass that shine each in its own way.
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
global uniform float sky_night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;       // alpha: 0 lamp
uniform sampler2D occlusion : filter_linear_mipmap_anisotropic, repeat_disable;                 // shade, roughness, metal, faction
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec4 faction : source_color, instance_index(1) = vec4(.0,.75,.86,1.);
instance uniform float glow : instance_index(2) = .18;  // 0 no energy, .18 standby, 1 production
instance uniform vec4 plate : source_color, instance_index(12) = vec4(.0,.75,.86,1.);   // the paint of the side on the plates (Tank.OWN_SIDES); `faction` is its light
instance uniform float beat : instance_index(13) = -1.;  // of the distant view only: the lamp of the mast beats there as near
instance uniform float mood : instance_index(5) = 0.;   // -1 held back .. 1 driven, as in building.gdshader
instance uniform float wound : instance_index(7) = 0.;  // 0 whole .. 1 about to fall
instance uniform vec4 grime : instance_index(10) = vec4(0.);     // vfx/wear.gdshaderinc: dust, soot, chips, its own number
instance uniform float ground : instance_index(11) = -1000.;    // height of the ground it stands on
uniform vec4 shop = vec4(0.);   // the hall of a factory: half width, back, front (of the model), 1 on; 0: no hall, as in other houses
uniform float self_light = 0.;              // the whole part shines weakly with its own paint while it has energy (crystals of the separator of T3)
uniform float side_light = 0.;              // 1: the glass shines in the colour of the side, brightest in the middle (the drawing of its brightness is in the paint). 0: blue, as in all older houses
uniform vec3 soil = vec3(.84,.64,.39);      // linear, as the dust under the tracks
#include "res://vfx/wear.gdshaderinc"
varying float tall_;             // height in the world
instance uniform float alarm : instance_index(9) = 0.;  // 1 cut off from the energy: only the red lamp is left
varying vec3 spot;               // of the model, for the soot
varying flat float own_time;     // houses do not blink all together
#ifdef MORE
instance uniform float wear : instance_index(3) = 0.;       // bits of the groups, as in house_more.gdshader
instance uniform float rise : instance_index(4) = 0.;       // of the groups that slide out of each other, 0..1, as in house_more.gdshader
uniform float lift_first = 99.;
uniform float lift_step = 0.;
instance uniform vec2 fresh : instance_index(6) = vec2(0.); // the group that is being made and the height it has reached
varying flat float group;
varying float high;
void vertex(){
	group=floor(UV2.x);
	if((int(wear)>>int(group)&1)==0) VERTEX=vec3(0.);
	else if(group>=lift_first) VERTEX.y+=rise*lift_step*(group-lift_first+1.);
	high=VERTEX.y;
	spot=VERTEX;
	tall_=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
	own_time=fract((MODEL_MATRIX[3].x*.37+MODEL_MATRIX[3].z*.23));
}
#else
instance uniform vec2 sway : instance_index(8) = vec2(0.);  // of what stands on a spring, metres at its tip
void vertex(){
	spot=VERTEX;
	tall_=(MODEL_MATRIX*vec4(VERTEX,1.)).y;
	own_time=fract((MODEL_MATRIX[3].x*.37+MODEL_MATRIX[3].z*.23));
	VERTEX.xz+=sway*COLOR.r;
	VERTEX.y-=dot(sway,sway)*.5*COLOR.r;
}
#endif
varying float rough;
varying vec3 mirror;             // how much comes back straight on
void fragment(){
#ifdef MORE
	bool made=group==fresh.x && fresh.x>0.;
	if(made && high>fresh.y) discard;
	if(!FRONT_FACING && !made) discard;
#endif
	vec4 texel=texture(atlas,UV);
	vec4 orm=texture(occlusion,UV);
	vec3 form=texture(relief,UV).rgb;
	vec2 q=form.rg*2.-1.;
	vec3 n=normalize(TANGENT*q.x+BINORMAL*q.y+NORMAL*sqrt(max(0.,1.-dot(q,q))));
	NORMAL=n;
	float ao=orm.r;
	float mask=orm.a;
	float lamp=1.-smoothstep(.10,.40,texel.a+mask);
	vec3 sheet=mix(texel.rgb*1.24,plate.rgb*clamp(texel.g*1.84,.0,1.22),mask)*vec3(.735,.699,.650);
	sheet=mix(sheet,sheet*vec3(1.,1.02,1.08),orm.b);
	vec3 up=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float worn=orm.g;
	float metal=orm.b;
	wear_on(sheet,worn,metal,grime,soil,spot,tall_-ground,1.3,(1.-ao)*.9,form.b,up.y);
	sheet*=1.-.33*mask*max(-mood,0.);
	float power=clamp(beat>=0. && distance(spot,vec3(3.66,8.27,1.72))<.6 ? beat : glow,0.,1.2);
	power*=1.-smoothstep(.66,.74,wound)*step(.42,fract(sin(floor(TIME*9.+own_time*40.))*43.7));      // the wires are torn: the lamps flicker
	power*=mix(1.+max(mood,0.)*(.30+.26*sin(TIME*4.4)),.20+.07*sin(TIME*.8),max(-mood,0.));
	// the light of the hall dies away towards the back and on the walls, as on the drawing of the factory
	if(shop.w>0. && abs(spot.x)<shop.x && spot.z>shop.y && spot.z<shop.z && spot.y<2.1){
		float near_=smoothstep(-1.2,1.9,spot.z);      // the eye sees the hall from about this depth on
		power*=mix(.6-.3*sky_night,4.6*(1.-.55*sky_night),near_*sqrt(near_))*mix(.6,1.,smoothstep(.3,.8,(INV_VIEW_MATRIX*vec4(n,0.)).y))*(1.-.3*sky_night);
	}
	float v=clamp(texel.r,0.,1.);
	vec3 lit=mix(vec3(.035,.80,.96),vec3(1.05,.56,.13),clamp(mood,0.,1.)*.92)*v*power*2.4;
	vec3 off=vec3(.018,.050,.064)*(.45+v);
	if(side_light>0.){
		vec3 glass=mix(faction.rgb,mix(faction.rgb,vec3(1.),.08),smoothstep(.35,1.,v));
		lit=mix(lit,mix(glass,vec3(1.05,.56,.13),clamp(mood,0.,1.)*.55)*(.10+v)*power*2.3,side_light);
		off=mix(off,faction.rgb*.045*(.35+v)+.012,side_light);
	}
	// lamps with a colour of their own: warm ones for the night, the red one on the top
	float bright=max(texel.r,max(texel.g,texel.b));
	float own=smoothstep(.3,.6,(bright-min(texel.r,min(texel.g,texel.b)))/max(bright,.01));
	float red=own*step(texel.g,texel.r*.10);
	float breath=.30+.70*pow(.5+.5*sin(TIME*1.9+own_time*6.3),3.);
	float flash=exp(-fract(TIME*.5+own_time)*6.)*3.2;
	lit=mix(lit,texel.rgb*mix(smoothstep(0.,.2,power)*(1.05+2.6*sky_night),mix(smoothstep(0.,.2,power)*(.35+breath)*(.9+1.3*sky_night),.12+flash,alarm),red),own);
	off=mix(off,mix(vec3(.10,.10,.095),texel.rgb*.14,red),own);
	vec3 back=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	rough=mix(worn,.12,lamp);
	mirror=mix(vec3(.045),sheet*1.25+.08,metal);
	float rim=pow(1.-clamp(dot(n,VIEW),0.,1.),5.);
	vec3 sky=mix(vec3(.10,.115,.07),vec3(.62,.72,.86),smoothstep(-.25,.65,back.y));      // meadow below, sky above
	vec3 shine=sky*(mirror+(1.-mirror)*rim*.5)*(1.-.72*rough)*ao*(1.-.75*lamp*own)*(1.-.65*mask);
	float open=mix(.40,1.,ao);
	ALBEDO=mix(sheet*open*(1.-.55*metal)*mix(1.,.80,mask),vec3(.02,.05,.06),lamp);
	EMISSION=mix(sheet*open*open*mix(vec3(.50,.47,.45),vec3(.62),mask)*mix(.66,1.12,up.y*.5+.5)*sky_fill,off*sky_fill+lit*(1.+.9*sky_night*(1.-own)),lamp)+shine*sky_fill;
	EMISSION+=sheet*self_light*min(power,1.)*(1.+1.2*sky_night);
#ifdef MORE
	if(made){
		vec3 heat=faction.rgb*1.5;
		EMISSION+=heat*exp(-(fresh.y-high)*6.);
		if(!FRONT_FACING){ALBEDO=vec3(0.);mirror=vec3(0.);EMISSION=vec3(.10,.10,.11)*sky_fill+heat*exp(-(fresh.y-high)*3.);}
	}
#endif
	ROUGHNESS=1.;
	SPECULAR=0.;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	vec3 beam=min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
	DIFFUSE_LIGHT+=ALBEDO*beam;
	float a=rough*rough;
	float h=max(dot(NORMAL,normalize(LIGHT+VIEW)),0.);
	float d=h*h*(a*a-1.)+1.;
	SPECULAR_LIGHT+=mirror*beam*min(a*a/(4.*d*d*max(a,.05)),3.2);
}
