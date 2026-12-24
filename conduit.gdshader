shader_type spatial;
// A soft patch of light travels along the pipe once per cycle.
instance uniform float distance_along = -9.;
instance uniform float power = 1.;
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
varying float path;
varying vec3 side;
void vertex(){path=-.43-VERTEX.x+max(6.36-VERTEX.y,0.);side=NORMAL;}
void fragment(){
	float e=1.-smoothstep(.0,1.15,abs(distance_along-path));
	e*=e;
	ALBEDO=vec3(.074,.084,.104);
	EMISSION=vec3(.028,.030,.038)+mix(faction.rgb,vec3(1.),.14)*.74*e*power*(.55+.45*clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.));
	ROUGHNESS=.8;
	SPECULAR=.08;
}
