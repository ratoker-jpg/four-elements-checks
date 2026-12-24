shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The soft dark of the place where a thing stands on the ground: a rounded box, darkest right at the wall, gone in a metre or two.
// The ground multiplies by it, so its drawing stays readable. INSTANCE_CUSTOM: half width, half length, how far it reaches, force.
varying flat vec4 box;
varying vec2 at;
varying flat vec2 place;
float dot_of(vec2 p){
	uvec2 k=uvec2(ivec2(p)+8192)*uvec2(1597334673u,3812015801u);
	return float((k.x^k.y)*1597334673u>>8u)/16777216.;
}
float grain(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(dot_of(i),dot_of(i+vec2(1.,0.)),f.x),mix(dot_of(i+vec2(0.,1.)),dot_of(i+vec2(1.)),f.x),f.y);
}
void vertex(){
	box=INSTANCE_CUSTOM;
	at=VERTEX.xz*2.*(box.xy+box.z);
	VERTEX.xz=at;
	place=MODEL_MATRIX[3].xz;
}
void fragment(){
	vec2 q=abs(at)-box.xy+box.z*.35;
	float d=length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-box.z*.35;
	float dark=1.-smoothstep(-box.z*.25,box.z,d);
	dark=pow(dark,1.35)*box.w;
	ALBEDO=mix(vec3(1.),vec3(.20,.23,.33),dark);      // cool, as the light of the sky is
	if(box.z>3.){       // round a house the grass is a little trodden
		float n=grain((at+place)*1.1)*.6+grain((at+place)*3.1)*.4;
		float bare=(1.-smoothstep(.45,1.55,d+(n-.5)*1.9))*box.w;
		ALBEDO*=mix(vec3(1.),vec3(.97,.86,.80),bare*.6);
	}
}
