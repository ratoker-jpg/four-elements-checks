shader_type spatial;
render_mode unshaded, shadows_disabled;
// A picture in the air (the samples and the spirals of the laboratory): light in the colour of the side, brighter at the edges.
// Without energy it fades from the top down and is not there at all.
instance uniform vec4 faction : source_color, instance_index(1) = vec4(0.,.75,.86,1.);
instance uniform float glow : instance_index(2) = 0.;   // 0 nothing .. 1 full
uniform float tall = .5;                                 // of the body, metres over the place it stands on
varying float high;
void vertex(){
	high=VERTEX.y/tall;
	if(glow<.01) VERTEX=vec3(0.);
}
void fragment(){
	if(high>glow*1.6) discard;
	float edge=1.-clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	vec3 hue=mix(faction.rgb,vec3(1.),.10);
	ALBEDO=min(hue*(.62+.85*edge)*(.55+.45*clamp(glow,0.,1.)),vec3(1.6));
}
