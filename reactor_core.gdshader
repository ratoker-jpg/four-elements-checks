shader_type spatial;
render_mode unshaded;
// Light of the overdrive reactor behind glass: the lens on top, the six windows and the slots under the clamps of the lid.
// At rest calm and deep in the colour of the side; near the blast it boils over, white-hot with orange veins.
global uniform vec3 sky_fill;
global uniform float sky_night;
instance uniform vec4 faction : source_color, instance_index(1) = vec4(0.,.75,.86,1.);
instance uniform float power : instance_index(2) = 0.;     // 0 dark glass .. .3 at rest .. .8 burning
instance uniform float near : instance_index(3) = 0.;      // to the blast, 0..1
instance uniform float flow : instance_index(4) = 0.;      // own time
instance uniform float lens : instance_index(5) = 0.;      // 1: the round one, brighter in the middle
varying vec3 here;
varying vec3 up;
float hash(vec3 p){return fract(sin(dot(p,vec3(12.9898,78.233,37.719)))*43758.5453);}
float noise(vec3 p){
	vec3 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){here=VERTEX;up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}
void fragment(){
	float r=length(here.xz)/1.04;
	float slot=(1.-lens)*step(3.4,here.y);
	float a=flow*.16*lens*(1.3-.6*min(r,1.));      // the middle turns faster
	vec3 p=vec3(here.x*cos(a)-here.z*sin(a),here.y*(1.-lens),here.x*sin(a)+here.z*cos(a));
	float n=noise(p*2.3+vec3(0.,flow*.22,0.))*.65+noise(p*5.3-vec3(0.,flow*.36,0.))*.35;
	float px=length(fwidth(here));
	float vein=(1.-smoothstep(.02,.13,abs(n-.5)))*clamp(.12/max(px,.001),.3,1.);
	float mid=mix(.45,1.-smoothstep(0.,1.,r),lens);
	float top=max(max(faction.r,faction.g),faction.b),low=.85*min(min(faction.r,faction.g),faction.b);
	vec3 deep=(faction.rgb-low)*top/max(top-low,.01);
	vec3 body=mix(deep*(.26+.55*n+.38*mid),mix(deep,vec3(1.),.22),vein*(.30+.35*mid));
	vec3 lit=body*power*(1.-slot)*(1.-.20*sky_night);
	// the heart, as on the drawing: nearly white in the middle of the lens and of every window (they look out every 45 degrees), never over 1
	float side=floor(atan(here.x,here.z)/.7853982+.5)*.7853982;
	float across=here.x*cos(side)-here.z*sin(side);
	float heart=mix(exp(-pow(across/.40,2.)-pow((here.y-2.505)/.17,2.))*(1.-slot),1.-smoothstep(.04,.60,r),lens);
	lit=mix(lit,mix(deep,vec3(1.),.86)*.95*(1.-.12*sky_night),heart*smoothstep(0.,.26,power));
	float seethe=clamp(vein*.55+mid*.65+(n-.35)*.7,0.,1.);
	vec3 hot=mix(vec3(1.10,.30,.03),vec3(1.75,1.30,.62),seethe);
	float over=near*mix(smoothstep(.05,.75,seethe+near*.55),1.,slot);
	lit=mix(lit,hot,over);
	vec3 off=(deep*.05*(.5+n)+.014)*sky_fill;
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float sky=pow(1.-face,4.)*.22+lens*smoothstep(.965,.99,dot(normalize(up),normalize(vec3(-.30,.72,.62))))*.25;
	ALBEDO=off+lit+vec3(.62,.72,.86)*sky*sky_fill*(1.-.7*near);
}
