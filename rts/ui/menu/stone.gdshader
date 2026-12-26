shader_type spatial;
render_mode unshaded,cull_back;
// Cut stone that carries the light of an element. fire: how bright it burns; UV.y the tone of a facet, UV.x distance to the edge.
#include "res://rts/ui/menu/studio.gdshaderinc"
uniform vec3 coat:source_color=vec3(.4,.8,.3);
uniform float fire=.5;
uniform float depth=0.;           // 1 the dark plate behind a sign
uniform float time=0.;
uniform float show=1.;
varying vec3 at;varying vec3 n0;
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;n0=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
	vec3 v=normalize(CAMERA_POSITION_WORLD-at);
	vec3 n=normalize(n0);
	float f=UV.y;
	float key=max(0.,dot(n,normalize(vec3(-.45,.75,.6))));
	float breath=.5+.5*sin(time*1.3+f*6.283+at.y*2.);
	vec3 deep=coat*coat*coat*.42;
	vec3 body=mix(deep,coat,.05+.62*key*key+.30*(f-.5)+.25*fire);
	vec3 white=mix(coat,vec3(1.),.62);
	vec3 c=body*(.55+.75*fire);
	c+=white*pow(key,5.)*(.22+.35*fire);
	c+=coat*fire*fire*(.35+.45*breath*f);
	c+=studio(reflect(-v,n),.12)*mix(coat,vec3(1.),.35)*.26;
	c+=white*smoothstep(.022,.0,UV.x)*(.20+.35*fire);
	if(depth>.5){
		c=deep*(.20+.55*key+.35*f)*(.55+.9*fire);
		c+=coat*fire*.55*smoothstep(.8,.0,length(at.xy-(MODEL_MATRIX*vec4(0.,0.,0.,1.)).xy)/1.2);
		c+=studio(reflect(-v,n),.2)*coat*.16;
		c*=.45+.55*smoothstep(0.,.16,UV.x);
	}
	ALBEDO=c*show;
}
