shader_type spatial;
render_mode unshaded,shadows_disabled;
// The light of an object. UV.y: height, 0 at the foot. Up to `level` it has the colour of whoever takes it, above that its own.
instance uniform vec4 hue : source_color = vec4(.2,.9,.3,1.);
instance uniform vec4 calm : source_color = vec4(.80,.92,1.,1.);
instance uniform float level = 0.;
instance uniform float power = 1.;     // of the whole
instance uniform float rest = 1.;      // of what lies above the level
void fragment(){
	float h=UV.y;
	float x=abs(UV.x-.5)*2.;
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float wave=level+.018*sin(TIME*1.7+UV.x*3.+NORMAL.x*4.)*step(.01,level)*step(level,.99);
	float filled=1.-smoothstep(wave-.012,wave+.012,h);
	vec3 c=mix(calm.rgb*rest,hue.rgb,filled);
	vec3 hot=mix(c,sqrt(max(c,vec3(0.))),.30);
	float edge=1.-smoothstep(.80,1.,x);                      // the facets part from each other
	float drift=.93+.07*sin(TIME*.9+h*5.+NORMAL.x*2.);
	vec3 lit=mix(c*.55,hot*1.45,smoothstep(.10,.95,face))*mix(.68,1.,edge)*drift;
	lit+=hue.rgb*.9*exp(-pow((h-wave)*26.,2.))*step(.01,level)*step(level,.99);     // the surface of it
	vec3 off=mix(vec3(.030,.040,.048),vec3(.07,.085,.095),face)*mix(.7,1.,edge);
	ALBEDO=min(off*(1.-min(power,1.))+lit*power,vec3(1.75));
}
