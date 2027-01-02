shader_type spatial;
// Clear glass of a house (generator, separator): what glows behind it must be seen. The body is a shell with an outer and an inner skin, both
// face outwards from the material, so of each side of the vessel the eye gets one skin: the near outer one and the far inner one.
// far_side 1: only the far wall, lit from within, priority -1. far_side 0: the near wall, a thin film with a gleam, priority 0 (next_pass).
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;
global uniform vec3 sky_fill;
global uniform float sky_night;
uniform float far_side = 0.;
uniform vec2 low_high = vec2(3.76,5.78);  // of the glass, metres of the house
instance uniform vec4 faction : source_color, instance_index(1) = vec4(.0,.75,.86,1.);
instance uniform float glow : instance_index(2) = .18;
varying vec3 at;
varying float outer;
void vertex(){ at=VERTEX; outer=dot(NORMAL.xz,VERTEX.xz); }
void fragment(){
	if((outer>0.)==(far_side>.5)) discard;
	float t=clamp((at.y+3.76-low_high.x)/(low_high.y-low_high.x),0.,1.);   // the node stands at the foot of the glass
	float face=clamp(dot(NORMAL,VIEW),0.,1.);
	float edge=pow(1.-face,2.5);
	float power=clamp(glow,0.,1.2);
	float belly=smoothstep(0.,.18,t)*(1.-smoothstep(.72,1.,t));
	float top=max(max(faction.r,faction.g),faction.b), low=.85*min(min(faction.r,faction.g),faction.b);
	vec3 deep=(faction.rgb-low)*top/max(top-low,.01);   // light that went through the glass: the same hue without the white of the lamp, else the vessel is milky
	ALBEDO=vec3(.02,.03,.03);
	if(far_side>.5){
		EMISSION=deep*(.10*sky_fill+power*(.30+.55*belly)*(.55+.45*face));
		ALPHA=.88;
	}else{
		vec3 back=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).xyz;
		vec3 sky=mix(vec3(.10,.115,.07),vec3(.62,.72,.86),smoothstep(-.25,.65,back.y))*sky_fill;
		float gleam=smoothstep(.35,.75,t)*(1.-smoothstep(.80,.94,t));
		EMISSION=deep*power*(.50+.36*edge)+sky*(.015+.75*edge+.10*gleam);
		ALPHA=.44+.34*edge;
	}
	ROUGHNESS=1.; SPECULAR=0.;
}
void light(){ DIFFUSE_LIGHT+=ALBEDO*max(dot(NORMAL,LIGHT),0.)*ATTENUATION*LIGHT_COLOR/PI; }
