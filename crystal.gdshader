shader_type spatial;
render_mode unshaded;
// Clear blue mineral. COLOR.r facet tone, UV.x metres to the facet edge, UV2.x height along the crystal, UV2.y number.
varying vec3 here;
varying vec3 up;
void vertex(){here=VERTEX;up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}
void fragment(){
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float sun=clamp(dot(normalize(up),normalize(vec3(-.35,.68,.62)))*.5+.5,0.,1.);
	float tone=clamp(COLOR.r*.66+(sun-.50)*.85,0.,1.);
	float h=clamp(UV2.x,0.,1.);
	vec3 c=mix(vec3(.004,.060,.42),vec3(.020,.30,.92),smoothstep(0.,.62,tone));
	c=mix(c,vec3(.20,.66,1.),smoothstep(.55,1.,tone)*.80);
	// depth: the middle of a facet looks into the body, inner facets shift with the view
	vec3 dir=normalize((inverse(MODEL_MATRIX)*INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
	vec3 deep=here-dir*.34;
	float core=smoothstep(.02,.20,UV.x)*face;
	c*=mix(1.18,.52,core);
	float a=dot(deep,vec3(2.1,.75,1.3))+UV2.y*1.7;
	float b=dot(deep,vec3(-1.5,.9,1.9))+UV2.y*.9;
	float inner=smoothstep(.30,.36,abs(fract(a)-.5))*.5+smoothstep(.34,.39,abs(fract(b)-.5))*.5;
	c+=vec3(.02,.20,.42)*inner*core*.65;
	// pale tip, glowing root
	c=mix(c,vec3(.36,.80,1.),smoothstep(.6,1.05,h)*.34*(.35+tone));
	float root=pow(1.-h,2.6);
	c+=vec3(.06,.62,.95)*root*.80;
	float px=max(fwidth(UV.x),.0005);
	float ridge=1.-smoothstep(.012,.012+px,UV.x);
	c=mix(c,vec3(.62,.95,1.),ridge*.34);
	ALBEDO=c;
}
