shader_type canvas_item;
// The dark ground of the loading page and of the first picture (splash.png is baked from it, tools/splash).
uniform vec3 coat:source_color=vec3(.5);
uniform float tint=0.;
float hash(vec2 p){p=fract(p*vec2(.1031,.1030));p+=dot(p,p.yx+33.33);return fract((p.x+p.y)*p.x);}
void fragment(){
	vec2 q=UV-.5;
	vec3 c=mix(vec3(.030,.042,.052),coat*.10,.35*tint)*(1.25-dot(q,q)*1.1);
	COLOR=vec4(c+(hash(FRAGCOORD.xy)-.5)/255.*2.2,COLOR.a);
}
