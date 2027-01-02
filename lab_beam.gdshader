shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// The light of the projector on the arm of the laboratory: a cone, strong at the lens, with a bright ring where it meets the table.
instance uniform vec4 faction : source_color, instance_index(1) = vec4(0.,.75,.86,1.);
instance uniform float glow : instance_index(2) = 0.;
uniform float tall = .955;
varying vec3 at;
void vertex(){
	at=VERTEX;
	if(glow<.01) VERTEX=vec3(0.);
}
void fragment(){
	float h=clamp(at.y/tall,0.,1.);
	float r=length(at.xz)/.42;
	float foot=1.-smoothstep(.02,.05,h);
	float ray=.75+.25*cos(atan(at.z,at.x)*6.);
	float side_=mix(.30,.95,h*h)*ray;
	float disc=foot*(.35+1.1*smoothstep(.80,.96,r));
	ALBEDO=mix(faction.rgb,vec3(1.),.12)*mix(side_,disc,foot)*clamp(glow,0.,1.);
}
