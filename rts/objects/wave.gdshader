shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,depth_test_disabled,shadows_disabled,cull_front,fog_disabled;
// One wave from an object that has just been taken: a ring that runs over the ground and over whatever stands there.
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
instance uniform vec4 hue : source_color = vec4(.2,.9,.3,1.);
instance uniform float age = 1.;
instance uniform float reach = 30.;
varying flat vec3 middle;
void vertex(){middle=MODEL_MATRIX[3].xyz;}
void fragment(){
	if(age>=1.) discard;
	vec4 v=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,texture(depth,SCREEN_UV).r,1.);
	vec3 w=(INV_VIEW_MATRIX*vec4(v.xyz/v.w,1.)).xyz-middle;
	float r=length(w.xz);
	float head=reach*(1.-pow(1.-age,2.2));
	float front=1.-smoothstep(head,head+.35,r);
	float tail=smoothstep(head-mix(2.,7.,age),head,r);
	float line=exp(-pow((r-head+.35)/.42,2.));
	float k=(front*tail*tail*.50+line*.85)*pow(1.-age,1.15);
	ALBEDO=mix(hue.rgb,sqrt(hue.rgb),line*.35)*k;
}
