shader_type spatial;
render_mode unshaded,blend_add,cull_disabled,depth_draw_never,shadows_disabled;
// Sheet of light between emitters and the layer: strong at the top edge and where it touches, threads run down it.
uniform vec3 hue : source_color = vec3(.3,1.,.3);
uniform float power = .5;
uniform float size = 1.;       // metres along the sheet
varying vec2 at;               // 0..1 along, 0 top 1 bottom
void vertex(){at=vec2(dot(VERTEX.xz,vec2(1.))+.5,.5-VERTEX.y);}
void fragment(){
	float x=at.x*size;
	float px=clamp(fwidth(x)*3.,0.,1.);
	float threads=mix(.55+.45*sin(x*17.+sin(x*5.)*2.)*sin(x*7.3-TIME*2.),.6,px);
	float fall=.8+.2*sin(at.y*9.-TIME*11.+sin(x*3.)*2.);
	float edges=.42+.75*exp(-at.y*7.)+.95*exp(-(1.-at.y)*9.);
	ALBEDO=hue*threads*fall*edges*power;
}
