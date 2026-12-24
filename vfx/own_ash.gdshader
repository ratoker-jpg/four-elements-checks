shader_type spatial;
// Our own tank burnt out: soot nearly black round the engine, the vents and the hatches, red scale on the bare edges, grey ash on what looks up.
#include "res://vfx/own_life.gdshaderinc"
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float gun = 0.;
uniform vec4 moves[24];
uniform vec4 fires[8];            // place and reach, from own_*.json; none: the places of the first pair
uniform int burning = 0;
instance uniform vec2 belt_phase : instance_index(1);
instance uniform vec4 life : instance_index(3);
varying vec3 at;                  // the place on the machine, units of the model
varying float up;
varying float belt;               // 1 on the tracks: they have no place on the sheet
float hash(vec3 p){p=fract(p*.3183+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float cloud(vec3 p){
	vec3 i=floor(p);
	vec3 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
float fire(vec3 from,float reach){vec3 d=(at-from)/reach;return exp(-dot(d,d));}
void vertex(){
	belt=gun<.5&&COLOR.r>.001?1.:0.;
	at=VERTEX;
	vec3 v=VERTEX;
	vec3 n=NORMAL;
	vec3 t=TANGENT;
	if(belt<.5) own_move(moves[int(UV2.x+.5)],UV2.y>.5,gun,belt_phase,life,MODEL_MATRIX,COLOR.g,0.,v,n,t);
	VERTEX=v;
	NORMAL=n;
	TANGENT=t;
	up=normalize(mat3(MODEL_MATRIX)*n).y;
}
void fragment(){
	vec4 texel=belt>.5?vec4(vec3(.05),1.):texture(paint,UV);
	vec4 form=belt>.5?vec4(.5,.5,.8,1.):texture(relief,UV);
	NORMAL_MAP=vec3(form.rg,1.);
	float big=cloud(at*.021);
	float small=cloud(at*.075+7.);
	float grain=cloud(at*.31);
	float l=dot(texel.rgb,vec3(.3,.55,.15));
	// where it burnt: engine deck, side vents, ring under the turret / hatch, breech, mouth
	float soot=gun<.5?fire(vec3(0.,119.,214.),92.)*1.3+fire(vec3(114.,119.,157.),52.)+fire(vec3(-114.,119.,157.),52.)+fire(vec3(0.,125.,50.),104.)*.8+fire(vec3(0.,90.,-150.),46.)*.35
		:fire(vec3(-50.,70.,34.),44.)*1.2+fire(vec3(0.,78.,0.),50.)*.9+fire(vec3(0.,40.,-327.),58.)+fire(vec3(0.,30.,60.),40.)*.5;
	if(burning>0){
		soot=0.;
		for(int i=0;i<burning;i++) soot+=fire(fires[i].xyz,fires[i].w);
	}
	soot=smoothstep(.16,.66,soot*(.55+.9*small)+big*.30);
	vec3 skin=mix(vec3(.040,.036,.034),vec3(.155,.128,.108),smoothstep(.04,.55,l)*(.55+.6*small));
	float bare=smoothstep(.36,.62,l)*step(belt,.5);                       // edges the paint had left before
	float scale_=clamp(bare*1.1+smoothstep(.60,.84,big*.55+small*.55)*.75,0.,1.)*(1.-soot*.75);
	skin=mix(skin,mix(vec3(.27,.092,.030),vec3(.15,.050,.024),grain),scale_*.85);
	skin=mix(skin,vec3(.0085,.0080,.0080),soot*.94);
	float ash=smoothstep(.55,.95,up)*smoothstep(.30,.86,small*.40+grain*.38+(1.-big)*.32)*(1.-soot*.8);
	skin=mix(skin,vec3(.30,.29,.275)*(.8+.4*grain),ash*.62);
	skin*=mix(.30,.82,form.b);
	ALBEDO=skin;
	float ember=smoothstep(.50,.22,form.b)*smoothstep(.45,.95,soot)*smoothstep(.50,.75,cloud(at*.12+vec3(0.,TIME*.9,0.)));
	EMISSION=vec3(1.7,.36,.05)*ember*step(belt,.5);
	ROUGHNESS=.95;
	SPECULAR=.12;
}
