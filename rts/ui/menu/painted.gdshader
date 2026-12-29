shader_type spatial;
render_mode unshaded,cull_back;
// The four signs inside the word: their shapes are filled with the same painting the numeral is made of.
uniform sampler2D picture:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform vec2 heart;               // the middle of the sign in its mesh
uniform vec2 window;              // where it looks at the picture
uniform float zoom=.2;            // how much of the picture a metre of the sign takes
uniform vec2 way=vec2(0.);        // where the paint runs
uniform float clock=0.;
uniform float show=1.;
varying vec2 at;varying vec3 n0;
void vertex(){at=VERTEX.xy-heart;n0=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
	vec2 p=window+vec2(at.x,-at.y)*zoom;
	float a=fract(clock),b=fract(clock+.5);
	vec3 c=mix(texture(picture,p-way*(a-.5)).rgb,texture(picture,p-way*(b-.5)).rgb,abs(a*2.-1.));
	vec3 n=normalize(n0);
	c*=.62+.42*max(0.,dot(n,normalize(vec3(-.35,.75,.65))))+.12*n.z;
	c+=vec3(.9,.95,1.)*(1.-smoothstep(0.,.05,UV.x))*step(.2,n.z)*.22;
	ALBEDO=c*show;
}
