shader_type spatial;
render_mode unshaded;
// Core of the shield generator: a ball of cells with bright seams, in the light of the side. Dark glass without energy.
// The cells lie round 42 even points of a sphere (corners and middles of the edges of an icosahedron).
global uniform vec3 sky_fill;
global uniform float sky_night;
instance uniform vec4 faction : source_color, instance_index(1) = vec4(0.,.75,.86,1.);
instance uniform float power : instance_index(2) = 0.;     // 0 no energy .. 1 at work
instance uniform float flare : instance_index(3) = 0.;     // a shield goes to somebody
instance uniform float sweep : instance_index(4) = 0.;     // where the light inside is now, radians
const float A=.525731;
const float B=.850651;
const float C=.809017;
const float D=.309017;
varying vec3 here;
varying vec3 up;
void vertex(){here=VERTEX;up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}
// the points come in fours (two of three signs), three ways round: 12 corners, 24 + 6 middles
void near(vec3 d,vec3 p,inout vec3 best){
	float q=dot(d,p);
	if(q>best.x){best.y=best.x;best.x=q;best.z=fract(dot(p,vec3(3.17,7.31,5.73))*4.1);}
	else if(q>best.y) best.y=q;
}
void fragment(){
	vec3 d=normalize(here);
	vec3 best=vec3(-2.,-2.,0.);
	// of each set only the points on the side of d can be the nearest two; the weak axis is taken both ways
	vec3 s=vec3(d.x<0. ? -1. : 1.,d.y<0. ? -1. : 1.,d.z<0. ? -1. : 1.);
	for(int k=0;k<4;k++){
		vec3 t=s*vec3(1.);
		if(k==1) t.x=-t.x;
		if(k==2) t.y=-t.y;
		if(k==3) t.z=-t.z;
		if(k!=1) near(d,vec3(0.,A,B)*t,best);
		if(k!=2) near(d,vec3(B,0.,A)*t,best);
		if(k!=3) near(d,vec3(A,B,0.)*t,best);
		near(d,vec3(.5,D,C)*t,best);
		near(d,vec3(C,.5,D)*t,best);
		near(d,vec3(D,C,.5)*t,best);
	}
	near(d,vec3(s.x,0.,0.),best);
	near(d,vec3(0.,s.y,0.),best);
	near(d,vec3(0.,0.,s.z),best);
	float gap=acos(clamp(best.y,-1.,1.))-acos(clamp(best.x,-1.,1.));      // 0 on a seam
	float px=fwidth(d.x)+fwidth(d.y)+fwidth(d.z);
	float seam=(1.-smoothstep(.035,.055+px,gap))*clamp(.09/max(px,.001),.25,1.);
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float top=max(max(faction.r,faction.g),faction.b), low=.85*min(min(faction.r,faction.g),faction.b);
	vec3 deep=(faction.rgb-low)*top/max(top-low,.01);
	float turn=.5+.5*dot(normalize(d.xz+vec2(1e-4)),vec2(cos(sweep),sin(sweep)));
	float body=.42+.26*best.z+.30*pow(turn,3.)+.35*smoothstep(.45,1.,face);
	vec3 lit=mix(deep*body,mix(deep,vec3(1.),.16)*1.25,seam*.75);
	lit*=power*(1.-.15*sky_night)*(1.+.75*flare);
	vec3 off=(deep*.055*(.6+.8*best.z)+.016+seam*.03)*sky_fill;
	float sky=pow(1.-face,4.)*.22+smoothstep(.955,.99,dot(normalize(up),normalize(vec3(-.30,.72,.62))))*.35;
	ALBEDO=off+lit+vec3(.62,.72,.86)*sky*sky_fill;
}
