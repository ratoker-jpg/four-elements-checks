shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_disabled,shadows_disabled;
// A rotor of the repair drone at full speed: dark steel blades drawn out into a haze, eight of them as on the drawing, that seem to creep round.
global uniform vec3 sky_fill;
void fragment(){
	vec2 p=UV*2.-1.;
	float r=length(p);
	float a=atan(p.y,p.x)+r*.55;                        // the blades are swept
	float blade=smoothstep(.15,.85,.5+.5*cos(a*8.-TIME*9.));
	float gleam=pow(.5+.5*cos(a*8.-TIME*9.+.9),6.);     // the edge that meets the light
	float body=smoothstep(.20,.30,r)*(1.-smoothstep(.93,1.,r));
	float tip=smoothstep(.84,.93,r)*(1.-smoothstep(.95,1.,r));
	ALBEDO=(mix(vec3(.040,.040,.042),vec3(.105,.100,.095),blade)+vec3(.16,.155,.15)*gleam*.7+vec3(.10)*tip)*sky_fill;
	ALPHA=body*(.16+.44*blade+.14*tip);
}
