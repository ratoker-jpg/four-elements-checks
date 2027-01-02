shader_type spatial;
// Our own tanks (blender/own). The colour of the side and the light answer as in enamel.gdshader (harvester, builder);
// steel answers with a cold gleam, rubber with none. The parts move here, see Tank.MOVES.
#include "res://vfx/own_life.gdshaderinc"
global uniform vec3 sky_fill;
global uniform float sky_night;
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;  // alpha: .12 colour of the side, .56 paint, 1 lamp
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;               // relief, relief, shade, metal
uniform vec3 team : source_color = vec3(.1,.8,.2);      // the paint, Tank.OWN_SIDES
uniform vec3 flag : source_color = vec3(.1,.8,.2);      // the lights, the bright colour of the side as everywhere, Tank.SIDES
uniform float night_green = 1.;     // the paint at night: its green so many times stronger; by day (sky_night 0) it does nothing, Tank.OWN_NIGHT
uniform float gun = 0.;
uniform float narrow = 0.;          // 1: lamps a few points wide (M3): far away white mixes with the dark round it, so the light of the side is told by blue against red, not by white
uniform float glow = .75;          // the lamps by day; the narrow ones of the level M3 need more
uniform vec4 moves[24];           // kind, pivot
instance uniform vec2 belt_phase : instance_index(1);
instance uniform float wetness : instance_index(2);
instance uniform vec4 life : instance_index(3);     // hull: roughness, clock; gun: tilt, recoil, lean of the aerial
instance uniform vec4 work : instance_index(4);     // what a firing gun does with its barrels, belt and cases
instance uniform float rise : instance_index(6) = 0.; // a machine of nodes: how high the origin of this node stands over the machine, metres; 0 for a tank (one mesh)
uniform float clean=.75;           // how light clean paint is on the sheet (green x 3.25); the first guns were painted lighter, Tank.CLEAN
// A gun that gathers its shot (Relsa): the line between the rails and the gaps between the accumulators are its gauge, Tank.show_charge().
instance uniform vec2 charge : instance_index(5) = vec2(1.,0.);   // how full the accumulators are after the last shot; how far the charge before the next one has come
uniform vec4 charge_line=vec4(0.);   // depth of the line at the neck and at the muzzle, depth of the rear accumulator, step to the next; all 0: the gun has no such lights
uniform vec2 charge_slit=vec2(0.,1.);// bottom and top of the accumulators
uniform vec3 charge_colour : source_color = vec3(.5,.85,1.);
uniform vec4 ring=vec4(0.);          // where the turret sits: the place and 1. The hull is softly dark round it
uniform float under=.4538;           // how dark
uniform float joints=.6979;           // how much of the baked shade stays in the sun
uniform float wall=.5957;            // how dark a wall is beside the roof: every plate its own tone, whatever the sun does
uniform float fill=.05;            // light of its own in the paint: little, or the shade of the corners and the sun drown in it
uniform float warm=.14;            // the white armour keeps warm in the shade: the air of the match is blue
uniform float bounce=.55;           // light thrown back by the ground: a wall turned away from the sun is dim and warm, not black and cold
uniform float hold=.9094;            // a slope turned away from the sun keeps this share of its place beside the roof: the hull has its shape in every turn (reports/201)
uniform float lift=1.1698;           // and is this much lighter than a wall
uniform float thaw=1.;              // the armour in a cast shadow: the blue of the air is taken out of it, on the drawings a shadow on it is warm
uniform float sheen=.0136;           // the gleam of paint; more of it and a slope turned to the sun is as light as the roof
uniform float edge=.4011;             // the bare edge: white in it
uniform float bare_gain=1.6417;       // and how many times lighter than the plate
uniform float crisp=1.;              // the plain coat (brief 220): its joints and edges lighter still, "crisp" in own_*.json
uniform float steel_tone=1.;
uniform float steel_deep=1.7123;       // more: the hollows of the running gear darker
uniform float gleam=.6791;
uniform vec4 lens=vec4(0.);          // the glass of the head lamps: middle and radius of its rim, 0: none. By day it is a lens, by night the same light as before
uniform vec2 lens_lean=vec2(1.,0.);   // cosine and sine of the lean of its axis upwards
varying float height;
varying vec3 spot;
varying float steel;
varying float pale;                // light armour that looks up
varying vec3 own;
varying vec4 facet;                // the plate itself, without the relief of the sheet; how much of a slope it is
void vertex(){
	vec3 v=VERTEX;
	vec3 n=NORMAL;
	vec3 t=TANGENT;
	if(gun>.5) gun_work(moves[int(UV2.x+.5)],work,COLOR.r,v,n,t);
	own_move(moves[int(UV2.x+.5)],UV2.y>.5,gun,belt_phase,life,MODEL_MATRIX,COLOR.g,TIME*11.,v,n,t);
	spot=VERTEX;
	VERTEX=v;
	NORMAL=n;
	TANGENT=t;
	height=(MODEL_MATRIX*vec4(v,0.)).y+rise;
}
// The head lamp by day (brief 220): a dark rim, behind the glass a bowl with its shade below, a bulb, the ribs of the glass, a light spot above. eye: the way to the camera in the axes of the model.
// at: place on the glass, 1 is its rim. The bowl lies deeper than the glass and moves behind it when the tank turns. fine: a point of the screen in the same measure, what is thinner fades.
vec3 lamp_by_day(vec2 at,vec2 eye,float fine){
	float r=length(at);
	vec2 q=at-eye*.30;
	float d=length(q);
	float near=1.-smoothstep(.05,.16,fine);
	float rib=cos(at.x*34.56)*(1.-smoothstep(.045,.11,fine));
	vec3 c=mix(vec3(.036,.045,.058),vec3(.29,.34,.395),smoothstep(-.75,.55,q.y))*(1.-.45*smoothstep(.35,.85,d));
	c+=vec3(.10,.13,.16)*exp(-(q.x-.18)*(q.x-.18)/.10-(q.y+.42)*(q.y+.42)/.03);
	c*=1.-.55*near*exp(-pow((d-.20)/.05,2.));
	c+=vec3(.30,.32,.32)*near*exp(-pow(d/.13,2.));
	c*=1.+.20*rib*sqrt(max(1.-at.x*at.x,0.));
	c=mix(c,vec3(.86,.93,1.),min(1.15*(1.+.10*rib)*exp(-(at.x+.20)*(at.x+.20)/.085-(at.y-.40)*(at.y-.40)/.035),1.));
	c+=vec3(.22,.26,.30)*near*exp(-pow((r-.76)/.035,2.))*smoothstep(-.1,.7,-at.y);
	return mix(c,vec3(.010,.012,.015),smoothstep(.82-.035-fine*.5,.82+.035+fine*.5,r));
}
// x: how bright the light of this place is, y: how much of it falls on what stands round it. The accumulators are black until the charge begins, then the colour of the side
// shines out of the gaps between them, from the rear one to the rails; the charge runs along the line from the neck to the muzzle; the shot is one flash of the whole line, then it is dark.
vec2 charge_light(vec3 at,float flash){
	if(abs(at.x)<9.){
		float s=(at.z-charge_line.x)/(charge_line.y-charge_line.x);
		float in_=smoothstep(.0,.012,s)*smoothstep(1.02,1.,s)*smoothstep(38.,42.,at.y);
		float front=charge.y*1.12;
		float run=smoothstep(front,front-.10,s)*step(.001,charge.y);
		float wave=exp(-pow((s-front+.04)/.05,2.))*step(.001,charge.y);
		float power=.05+.55*charge.x*charge.x+run*(.7+1.5*charge.y)+wave*.9+5.*flash*flash;
		float off=length(vec2(max(abs(at.x)-.9,0.),max(at.y-55.,0.)*3.));      // the clamps over the line stay out of it
		return vec2(power,in_*power*exp(-off*off/11.));
	}
	float n=(at.z-charge_line.z)/charge_line.w;
	float gap=(fract(n)-.5)*charge_line.w;                                   // from the middle of the nearest gap
	float in_=step(56.,abs(at.x))*step(-.8,n)*step(n,3.8)*smoothstep(charge_slit.x-1.,charge_slit.x+1.,at.y)*smoothstep(charge_slit.y+3.,charge_slit.y-1.,at.y);
	float lit=smoothstep(-.6,.2,charge.y*5.6-1.-n)*step(.001,charge.y);
	return vec2(0.,in_*lit*(2.5+7.5*charge.y*charge.y)*exp(-gap*gap/5.));
}
void fragment(){
	vec4 texel=texture(paint,UV);
	vec4 form=texture(relief,UV);
	float lamp=smoothstep(.72,.92,texel.a);
	float side=1.-smoothstep(.22,.44,texel.a);
	float tone=texel.g*3.25/clean;                                       // 1 on clean paint, less in joints, more on bare edges
	float up=clamp(dot(NORMAL,normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz)),0.,1.);
	facet=vec4(normalize(NORMAL),smoothstep(.55,.66,up)*(1.-smoothstep(.94,.975,up))*side*(1.-lamp)*(1.-form.a)*(1.-sky_night));
	float plate=mix(wall,1.,smoothstep(.90,.985,up))*mix(1.,lift,facet.w*(1.-smoothstep(.85,.91,up)));
	// The moon is blue: a deep green is black and blue under it, so only its green is raised. The power: it is switched on early in the dusk, or the paint meets the lightness of the grass on its way (reports/216).
	vec3 dye=team*vec3(1.,mix(1.,night_green,pow(max(sky_night,0.),.333)),1.);
	vec3 bare=min(dye*bare_gain*crisp+.08*edge,vec3(1.));                         // a bare edge: the same colour much lighter, not white
	vec3 coat=mix(dye*min(pow(tone,1.5),1.2),bare,smoothstep(1.18,1.62,tone));
	float light=smoothstep(.30,.62,texel.r)*(1.-form.a);
	vec3 sheet=mix(texel.rgb*mix(1.18,1.30,light),coat,side)*mix(plate,1.,form.a*.6);
	sheet*=gun>.5?mix(1.02,1.14,smoothstep(.0,.42,height)):mix(.60,1.02,smoothstep(.05,.62,height));     // the top lighter, the bottom darker
	float shade=mix(.42,1.,form.b)*mix(1.,mix(under,1.,smoothstep(78.,112.,distance(spot.xz,ring.xz))),ring.w*smoothstep(-60.,-12.,spot.y-ring.y));
	sheet*=mix(1.,steel_tone*pow(shade,steel_deep-1.),form.a);
	NORMAL_MAP=vec3(form.rg,1.);
	ALBEDO=sheet*mix(vec3(.84,.83,.79),vec3(1.),side)*(1.-lamp);
	float rim=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 sky=vec3(.60,.57,.52)*sky_fill*form.a*(.05+.42*rim)*shade;       // bare steel stays warm and dark, only its gleam is cold
	float wallness=(1.-smoothstep(mix(.50,.35,side),mix(.94,.68,side),up))*(1.-form.a)*mix(1.,.5,side)*(1.-sky_night);
	EMISSION=mix(ALBEDO*(vec3(fill)+(1.-side)*warm*vec3(1.15,1.,.72)+wallness*bounce*vec3(1.20,1.,.72))*shade*sky_fill+sky,mix(texel.rgb,flag*1.15+.12,mix(smoothstep(.88,.97,texel.b),smoothstep(.55,.80,texel.b/max(texel.r,.02)),narrow))*mix(glow,2.6,sky_night)*(1.+1.4*gun*life.y),lamp);      // white on the sheet: a light of the side; the lamps of a gun flare with the shot
	if(lens.w>0.&&lamp>0.&&sky_night<.5){
		float side_=spot.x<0.?-1.:1.;
		vec3 q=(vec3(abs(spot.x),spot.yz)-lens.xyz)/lens.w;
		if(dot(q,q)<1.4){
			vec3 eye=normalize(transpose(mat3(MODEL_MATRIX))*(mat3(INV_VIEW_MATRIX)*VIEW));
			vec3 high=vec3(0.,lens_lean.x,lens_lean.y);
			vec3 ahead=vec3(0.,lens_lean.y,-lens_lean.x);
			vec2 at=vec2(q.x,dot(q,high));
			vec3 day=lamp_by_day(at,clamp(vec2(eye.x*side_,dot(eye,high))/max(dot(eye,ahead),.35),vec2(-1.2),vec2(1.2)),max(length(dFdx(at)),length(dFdy(at))));
			EMISSION=mix(EMISSION,day,lamp*(1.-smoothstep(0.,.5,sky_night)));
		}
	}
	if(charge_line.y!=0.){
		vec2 power=charge_light(spot,life.y);
		float line_=1.-step(9.,abs(spot.x));
		vec3 colour=mix(flag,charge_colour,line_);
		EMISSION=mix(EMISSION+colour*power.y*mix(.10,.16,line_)*mix(1.,1.5,sky_night),(colour*1.15+.12*min(power.x,1.5))*power.x*mix(1.,1.9,sky_night),lamp);
	}
	float damp=wetness*(1.-smoothstep(.31,.77,height));
	ALBEDO*=1.-.44*damp;
	EMISSION*=1.-.48*damp;
	AO=shade;
	AO_LIGHT_AFFECT=joints;
	steel=form.a;
	pale=(1.-side)*(1.-lamp)*(1.-form.a)*smoothstep(.5,.9,up)*(1.-sky_night)*shade;
	own=mix(vec3(1.),team/max(max(team.r,team.g),max(team.b,.01)),side*.7);
	ROUGHNESS=mix(.62,.36,form.a)-.30*damp;
	SPECULAR=.1;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	vec3 sun=LIGHT_COLOR/PI;
	float lit=cosine;
	if(LIGHT_IS_DIRECTIONAL){
		vec3 high=VIEW_MATRIX[1].xyz;
		float aside=dot(facet.xyz,LIGHT)-dot(facet.xyz,high)*dot(high,LIGHT);      // what the turn of the hull alone gives and takes
		lit=clamp(cosine-hold*facet.w*smoothstep(.35,.65,dot(high,LIGHT))*aside*smoothstep(0.,.15,cosine),0.,1.);
	}
	DIFFUSE_LIGHT+=min(sun*lit,vec3(1.5))*ATTENUATION;       // the engine multiplies it by ALBEDO itself: not here as well
	if(LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT+=vec3(.09,0.,-.19)*thaw*pale*(1.-ATTENUATION);
	float h=max(dot(NORMAL,normalize(LIGHT+VIEW)),0.);
	sun=min(sun,vec3(1.))*ATTENUATION*step(.001,cosine);
	SPECULAR_LIGHT+=sun*(steel*gleam*(vec3(.68,.71,.76)*pow(h,38.)*.72+vec3(.50,.50,.50)*pow(h,7.)*.12)+(1.-steel)*own*pow(h,22.)*sheen);
}
