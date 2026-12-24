shader_type spatial;
render_mode unshaded,shadows_disabled;
// Thin ring of light along the rim of the radar dish. UV.x: the way round, 0..1. A find sends a soft wave both ways round, once.
global uniform vec3 sky_fill;
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
instance uniform float power = 0.;
instance uniform float start = 0.;
instance uniform float age = 1.;       // 0 the wave starts .. 1 it has met itself and is gone
void fragment(){
	float way=abs(fract(UV.x-start+.5)-.5)*2.;       // 0 where it starts, 1 opposite
	float head=age*1.35-.12;
	float wave=smoothstep(head-.42,head,way)*(1.-smoothstep(head,head+.07,way))*(1.-smoothstep(.80,1.,age));
	float all=.35*exp(-pow((age-.86)/.07,2.));       // where the two halves meet the whole rim answers softly
	vec3 off=vec3(.10,.13,.15)*sky_fill;
	vec3 calm=vec3(.02,.36,.46);
	vec3 hot=mix(vec3(.12,1.05,1.25),vec3(1.1,1.3,1.35),.35);
	ALBEDO=mix(off,calm,power)+hot*clamp(wave+all,0.,1.)*power*1.1;
}
