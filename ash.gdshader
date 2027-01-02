shader_type spatial;
// Burnt skin: the drawing of the armour stays readable under uneven soot, edges and hollows keep their contrast.
uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 team : source_color = vec3(.5);
varying vec3 at;
void vertex(){ at=(MODEL_MATRIX*vec4(VERTEX,0.)).xyz; }
float patch_of(vec3 p){ return .5+.25*(sin(p.x*3.1+p.z*1.7)+sin(p.z*4.3-p.x*1.1+p.y*2.7)*sin(p.x*2.3+1.3)); }
void fragment(){
	vec3 c=texture(paint,UV).rgb;
	float l=dot(c,vec3(.3,.55,.15));
	float soot=clamp(patch_of(at),0.,1.);
	vec3 rust=mix(vec3(.34,.27,.23),vec3(.40,.20,.10),smoothstep(.45,.9,soot)*.7);
	ALBEDO=mix(vec3(.035,.03,.029),rust*1.5,clamp(.03+1.25*l*(1.-.6*soot),0.,1.));
	ROUGHNESS=.9;
}
