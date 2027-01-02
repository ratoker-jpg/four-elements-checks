shader_type spatial;
render_mode unshaded,blend_mix,depth_prepass_alpha,shadows_disabled,cull_disabled,fog_disabled;
// The sign of a buff over its object, turned to the camera. It leaves its depth: the fog of war then judges it by the place it hangs at. grow: 0 away, 1 there; it never gets smaller on the screen than `least`.
global uniform float sky_night;
uniform sampler2D picture : source_color, filter_linear_mipmap;
uniform float least = 62.;              // dots of a screen 1080 high
uniform float wide = 3.7;               // metres
instance uniform float grow = 1.;
instance uniform float big = 1.;        // the one point of a map wears a larger sign
instance uniform vec4 hue : source_color = vec4(.80,.92,1.,1.);
void vertex(){
	float metre=PROJECTION_MATRIX[1][1]*.5*1080.;        // dots in a metre, the camera has no perspective
	float s=max(wide,least/metre)*grow*big;
	vec3 o=MODEL_MATRIX[3].xyz+vec3(0.,sin(TIME*1.1+MODEL_MATRIX[3].x)*.14,0.);
	o+=INV_VIEW_MATRIX[0].xyz*VERTEX.x*s*1.5+INV_VIEW_MATRIX[1].xyz*(VERTEX.y*1.5+.5)*s;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(o,1.);
}
void fragment(){
	vec2 q=(UV-.5)*1.5+.5;
	vec4 t=all(greaterThan(q,vec2(.002)))&&all(lessThan(q,vec2(.998)))?texture(picture,q,-.6):vec4(0.);
	float far=length(UV*2.-1.);
	// a soft dark round it, so it reads on snow and on sand, and a breath of light in the colour of the object
	float veil=pow(max(0.,1.-far),1.4)*.62;
	vec3 back=mix(vec3(.01,.02,.03),hue.rgb,.25+.15*sky_night);
	ALBEDO=mix(back,t.rgb*mix(1.,.90,sky_night),t.a);
	ALPHA=max(t.a,veil*(1.-t.a)+t.a)*smoothstep(0.,.25,grow);
}
