shader_type spatial;
render_mode unshaded,shadows_disabled;
// Metal that takes heat: grey, dark red, orange, yellow. UV.x how much of it this place takes.
global uniform vec3 sky_fill;
instance uniform float heat = 0.;    // 0 cold .. 1 work .. 1.4 about to burst
instance uniform float flow = 0.;    // own time
varying vec3 here;
void vertex(){here=VERTEX;}
void fragment(){
	float wave=.88+.12*sin(here.y*3.1-flow*2.2+here.x*1.7);
	float h=heat*UV.x*wave;
	vec3 cold=vec3(.045,.040,.040)*sky_fill;
	vec3 c=mix(vec3(.42,.035,.004),vec3(1.25,.34,.03),smoothstep(.25,.75,h));
	c=mix(c,vec3(1.65,.98,.28),smoothstep(.75,1.35,h));
	ALBEDO=mix(cold,c,smoothstep(.03,.35,h));
}
