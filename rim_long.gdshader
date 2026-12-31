shader_type spatial;
render_mode unshaded,shadows_disabled,blend_add,cull_disabled,depth_draw_never;
// Light that runs over the long antenna of the radar when something is heard: along both edges of its hoop and, softly, over
// the slats between them (UV.y 1: an edge, 0: the slats). UV.x: along the antenna, 0..1. It starts at the end nearer to the find.
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
instance uniform float power = 0.;
instance uniform float start = 0.;     // 0..1 along the antenna
instance uniform float age = 1.;       // 0 the wave starts .. 1 it has reached the far end and is gone
void fragment(){
	float way=abs(UV.x-start)/max(start,1.-start);
	float head=age*1.42-.12;
	float wave=smoothstep(head-.50,head,way)*(1.-smoothstep(head,head+.09,way))*(1.-smoothstep(.80,1.,age));
	float all=.30*exp(-pow((age-.80)/.08,2.));       // the far end is reached: the whole edge answers softly
	float edge=step(.5,UV.y);
	vec3 hot=mix(faction.rgb,vec3(1.),.30);
	ALBEDO=hot*(wave*mix(.55,2.2,edge)+all*mix(.35,1.,edge))*power;
}
