shader_type spatial;
render_mode unshaded;
// Clear blue mineral. COLOR.r facet tone, UV.x metres to the facet edge, UV2.x height along the crystal, UV2.y number.
// nature: a body with depth (rts/nature): cracks and flats of the baked rock seen inside at two depths, a crust at the root, less light of its own.
uniform sampler2DArray coat : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float nature=0.;
global uniform vec3 sky_fill;
varying vec3 facet;
varying vec3 here;
varying vec3 up;
void vertex(){here=VERTEX;facet=NORMAL;up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}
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
	if(nature>.5){
		vec3 f=normalize(facet);
		vec3 side=normalize(abs(f.y)>.94?vec3(1.,0.,0.):vec3(f.z,0.,-f.x));
		vec3 fall=cross(side,f);
		vec2 own=vec2(UV2.y*.37,UV2.y*.71);
		vec3 far=here-dir*.62;
		vec4 near_=texture(coat,vec3(vec2(dot(here-dir*.16,side),dot(here-dir*.16,fall)*.6)/2.7+own,3.));
		vec4 deep_=texture(coat,vec3(vec2(dot(far,side),dot(far,fall)*.5)/3.3+own.yx+.4,3.));
		vec4 skin=texture(coat,vec3(vec2(dot(here,side),dot(here,fall)*.4)/4.2+own+.7,3.));
		// facets differ like day and night: those turned from the light look into the depth, the lit ones are nearly clear
		float fresh=step(.75,COLOR.g);                                  // a break: no polish, no crust
		float worn=step(.25,COLOR.g)*(1.-fresh);
		float lit=smoothstep(.12,.90,tone+(deep_.b-.5)*.16);
		vec3 body=mix(vec3(.003,.034,.215),vec3(.010,.165,.660),smoothstep(0.,.50,lit));
		body=mix(body,vec3(.075,.470,.920),smoothstep(.42,.92,lit));
		body*=mix(1.38,.62,core);                                       // light gathers along the edges of a facet
		body*=mix(1.,mix(.50,1.60,smoothstep(.24,.78,deep_.b)),core*.95);             // flats deep inside
		float crack=(1.-smoothstep(.08,.30,near_.b))*core;              // a crack holds air: it shines
		body+=vec3(.16,.44,.52)*crack*(.30+.70*lit);
		// growth lines across the sides, never quite even: no facet is a sheet of glass
		float ring_=here.y*3.1+UV2.y*5.+(skin.a-.5)*1.7;
		float line=smoothstep(.40,.50,abs(fract(ring_)-.5));
		body*=1.+(.26*line-.05)*smoothstep(1.02,.60,h)*(1.-fresh);
		body*=mix(.80,1.18,skin.b);
		body=mix(body,vec3(.33,.74,.98),smoothstep(.55,1.05,h)*.40*(.20+lit));        // the tip is clearer
		body=mix(body,vec3(.030,.260,.700)*mix(.55,1.75,near_.b),fresh*.75);          // rough break, frosted
		body=mix(body,vec3(.42,.80,1.),worn*(.42+.30*skin.b));                        // worn edges catch the light
		float crust=(1.-smoothstep(.01,.13,h+(skin.a-.5)*.14))*step(.12,UV.x+.12);
		body=mix(body,vec3(.075,.072,.086)*mix(.4,1.7,skin.b),crust*.72);
		float wide=max(fwidth(UV.x),.0005);
		float edge=(1.-smoothstep(.002,.008+wide,UV.x))*(1.-worn);
		body=mix(body,vec3(.40,.76,1.),edge*.30*(1.-crust));
		ALBEDO=body*mix(sky_fill,vec3(1.),.62);
	}else{
	// pale tip, glowing root
	c=mix(c,vec3(.36,.80,1.),smoothstep(.6,1.05,h)*.34*(.35+tone));
	float root=pow(1.-h,2.6);
	c+=vec3(.06,.62,.95)*root*.80;
	float px=max(fwidth(UV.x),.0005);
	float ridge=1.-smoothstep(.012,.012+px,UV.x);
	c=mix(c,vec3(.62,.95,1.),ridge*.34);
	ALBEDO=c;
	}
}
