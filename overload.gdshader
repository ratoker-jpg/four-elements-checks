shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,shadows_disabled,fog_disabled;
// Laid over the paint of any building that is being overdriven: joints, grilles and dark metal begin to glow. Strength 0..1.
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D occlusion : filter_linear_mipmap, repeat_disable;
instance uniform float strain : instance_index(3) = 0.;
instance uniform float flow : instance_index(4) = 0.;
varying vec3 here;
void vertex(){here=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec4 t=texture(atlas,UV);
	float l=dot(t.rgb,vec3(.3,.5,.2));
	float wide=dot(textureLod(atlas,UV,3.5).rgb,vec3(.3,.5,.2));
	float metal=smoothstep(.75,.95,t.a);
	float seam=smoothstep(.22,.62,(wide-l)/max(wide,.02))*metal;      // a dark line in something lighter
	float dark=(1.-smoothstep(.10,.24,l))*metal;                       // pipes, grilles, frames
	float nook=1.-texture(occlusion,UV2).r;
	// hot places wander slowly, more of them the stronger it is
	float spot=.5+.25*sin(here.x*1.3+here.y*2.1+flow*.9)+.25*sin(here.z*1.7-here.y*1.2-flow*.7);
	float h=strain*(.55+.75*spot);
	float glow=seam*1.5*smoothstep(.04,.50,h)+dark*(.03+1.15*nook*nook+.35*nook)*smoothstep(.18,.95,h);
	vec3 c=mix(vec3(.75,.05,.004),vec3(1.35,.42,.05),smoothstep(.22,.85,h));
	c=mix(c,vec3(1.5,.85,.25),smoothstep(.95,1.3,h)*seam);
	ALBEDO=c*glow;
}
