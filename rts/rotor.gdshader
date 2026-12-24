shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,shadows_disabled;
// A rotor at full speed: a pale disc, two soft blades that seem to creep round.
global uniform vec3 sky_fill;
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	float a=atan(p.y,p.x);
	float blade=pow(.5+.5*cos(a*2.-TIME*7.),3.);
	float body=smoothstep(.10,.22,r)*(1.-smoothstep(.93,1.,r));
	float rim=smoothstep(.80,.92,r)*(1.-smoothstep(.95,1.,r));
	ALBEDO=mix(vec3(.18,.42,.48),vec3(.62,.86,.90),blade*.6+rim*.5)*sky_fill;
	ALPHA=body*(.16+.20*blade+.24*rim);
}
