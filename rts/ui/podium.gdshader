shader_type spatial;
// The turntable under the tank: brushed steel, marks that turn with it, a soft dark spot of contact, the rim fades out.
render_mode specular_schlick_ggx,blend_mix;
uniform vec4 coat:source_color=vec4(.4,.8,.3,1.);
uniform float angle=0.;
varying vec3 at;
void vertex(){at=VERTEX;}
void fragment(){
	float r=length(at.xz);
	float a=atan(at.z,at.x)+angle;
	float w=fwidth(r);
	float disc=smoothstep(2.75+w,2.75-w,r);
	float ring=smoothstep(w,0.,abs(r-2.68)-.022);
	float inner=smoothstep(w,0.,abs(r-2.25)-.008);
	float tick=smoothstep(.02,.012,abs(fract(a/6.2831853*24.)-.5)/24.*6.28)*step(2.36,r)*step(r,2.52);
	float brushed=.5+.5*sin(r*150.);
	vec3 c=mix(vec3(.052,.062,.067),vec3(.066,.077,.082),brushed*.3);
	c=mix(c,vec3(.26,.29,.29),max(inner*.5,tick*.6));
	float touch=smoothstep(1.7,.35,length(at.xz*vec2(1.,1.)));
	c*=(1.-.5*touch)*.62;
	ALBEDO=c;
	EMISSION=coat.rgb*ring*.55;
	ROUGHNESS=.62;METALLIC=.0;
	ALPHA=disc;
}
