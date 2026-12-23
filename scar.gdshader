shader_type spatial;
render_mode unshaded,blend_premul_alpha,depth_draw_never,shadows_disabled;
// Burnt ground round the ruin of the reactor: black in the middle, tongues to the rim, cracks that glow and go dark.
uniform float force = 0.;
uniform float ember = 0.;
float hash(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1,1)),f.x),f.y);
}
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	float a=atan(p.y,p.x);
	float ray=noise(vec2(a*4.5,r*1.4))*.6+noise(vec2(a*11.,r*3.))*.4;
	float n=noise(p*9.);
	float dark=1.-smoothstep(.42,.99,r+(ray-.5)*.62+(n-.5)*.12);
	float vein=1.-smoothstep(0.,.07,abs(noise(p*7.+3.7)-.5));
	float hot=vein*(1.-smoothstep(.30,.72,r))*ember;
	ALPHA=dark*.80*force;
	ALBEDO=(vec3(.045,.038,.035)*ALPHA+vec3(2.2,.52,.05)*hot*force);
}
