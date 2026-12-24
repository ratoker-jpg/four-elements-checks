shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The soft dark of the place where a thing stands on the ground: a rounded box, darkest right at the wall, gone in a metre or two.
// The ground multiplies by it, so its drawing stays readable. INSTANCE_CUSTOM: half width, half length, how far it reaches, force.
varying flat vec4 box;
varying vec2 at;
void vertex(){
	box=INSTANCE_CUSTOM;
	at=VERTEX.xz*2.*(box.xy+box.z);
	VERTEX.xz=at;
}
void fragment(){
	vec2 q=abs(at)-box.xy+box.z*.35;
	float d=length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-box.z*.35;
	float dark=1.-smoothstep(-box.z*.25,box.z,d);
	dark=pow(dark,1.35)*box.w;
	ALBEDO=mix(vec3(1.),vec3(.20,.23,.33),dark);      // cool, as the light of the sky is
}
