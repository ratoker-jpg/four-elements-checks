shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
// The curtain of light under the arch of the laboratory of T3: pale upright stripes, clear between them, their light runs down.
// UV: x across, y from the top (0) to the deck (1).
instance uniform vec4 faction : source_color, instance_index(1) = vec4(0.,.75,.86,1.);
instance uniform float glow : instance_index(2) = 0.;
void vertex(){
	if(glow<.01) VERTEX=vec3(0.);
}
void fragment(){
	float x=UV.x*9.;
	float stripe=pow(.5+.5*cos((x-.5)*TAU),2.);
	float phase=fract(floor(x)*.618);
	float fall=.35+.65*pow(fract(UV.y*1.6-TIME*.9+phase),2.5);      // the bright end leads, downwards
	float side_=smoothstep(.40,.49,abs(UV.x-.5));
	float soft=smoothstep(0.,.08,UV.y);
	ALBEDO=mix(faction.rgb,vec3(1.),.30)*(.045+.34*stripe*fall+.45*side_)*soft*clamp(glow*1.6,0.,1.);
}
