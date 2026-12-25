shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The dark of the place where a stone sits in the ground: deepest under its edge, gone within a hand or two, never a perfect round.
// INSTANCE_CUSTOM: half width, half length, how far it reaches, force. It goes with its stone when a base lays its floor.
#include "res://rts/plating_root.gdshaderinc"
uniform sampler2D field_map : filter_linear_mipmap, repeat_enable;
varying flat vec4 box;
varying vec2 at;
varying vec2 place;
void vertex(){
	box=INSTANCE_CUSTOM;
	box.w*=grown(MODEL_MATRIX[3].xyz);
	at=VERTEX.xz*2.*(box.xy+box.z);
	VERTEX.xz=at;
	place=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
	float torn=(texture(field_map,place/4.3).a-.5)*.55;
	float d=(length(at/box.xy)-1.)*min(box.x,box.y);
	float dark=1.-smoothstep(-box.z*.35,box.z,d+torn*box.z);
	ALBEDO=mix(vec3(1.),vec3(.26,.27,.30),dark*dark*box.w);
}
