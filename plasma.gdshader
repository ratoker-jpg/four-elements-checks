shader_type spatial;
render_mode unshaded,shadows_disabled;
// The ball of the overdrive reactor: slow convection of hot cells, bright middle, darker rim.
instance uniform float heat = 0.;
instance uniform float flow = 0.;
varying vec3 dir;
float hash(vec3 p){return fract(sin(dot(p,vec3(12.9898,78.233,37.719)))*43758.5453);}
float noise(vec3 p){
	vec3 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){dir=normalize(VERTEX);}
void fragment(){
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float a=flow*.35;
	vec3 p=vec3(dir.x*cos(a)-dir.z*sin(a),dir.y,dir.x*sin(a)+dir.z*cos(a));
	float n=noise(p*2.6+vec3(0.,flow*.30,0.))*.65+noise(p*6.1-vec3(0.,flow*.5,0.))*.35;
	float vein=1.-smoothstep(.0,.16,abs(n-.5));
	float h=clamp(heat,0.,1.5);
	vec3 c=mix(vec3(.62,.07,.006),vec3(1.30,.42,.04),smoothstep(.3,.7,n));
	c=mix(c,vec3(1.75,1.15,.38),vein*.65+pow(face,3.)*.55*h);
	c*=mix(.62,1.05,face);
	ALBEDO=mix(vec3(.05,.035,.03),c,smoothstep(0.,.55,h))*(.85+.35*smoothstep(.9,1.4,h));
}
