shader_type spatial;
render_mode unshaded;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
// One grown cluster. COLOR.r: tone of the facet, COLOR.g: 1 rock bed. UV.x: metres to the nearest facet edge.
// UV2: height above the bed along the crystal 0..1, crystal number.
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
instance uniform float charge = 0.;   // 0 off .. 1 fully charged
instance uniform float burst = 0.;    // soft flare at the end of a cycle
varying vec3 here;
varying vec3 up;
void vertex(){
	here=VERTEX;
	up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;
}
void fragment(){
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	vec3 w=normalize(up);
	float sun=clamp(dot(w,normalize(vec3(-.45,.62,.64)))*.5+.5,0.,1.);
	float tone=clamp(-.06+.72*COLOR.r+.62*(sun-.35),0.,1.);
	float power=clamp(charge,0.,1.);
	// shell: pale, nearly colourless mineral, facets of clearly different depth
	float lum=mix(.10,.74,tone*tone*.6+tone*.4);
	vec3 pale=lum*vec3(.93,.98,1.)*sky_fill;
	vec3 hue=faction.rgb;
	// core: light seen through the facet, strongest in its middle and near the root
	float middle=smoothstep(.0,.16,UV.x);
	float root=1.-clamp(UV2.x,0.,1.);
	vec3 dir=normalize((inverse(MODEL_MATRIX)*INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
	vec3 deep=here-dir*.22;
	float vein=smoothstep(.80,.97,sin(deep.x*9.1+deep.y*3.3+UV2.y)*sin(deep.z*8.3-deep.y*4.1+UV2.y*2.));
	float core=face*middle*(.06+.62*root*root)+.22*vein*middle;
	// the colour climbs from the roots to the tips while the cluster charges
	float reach=smoothstep(0.,1.,clamp(power*1.75-.75*UV2.x,0.,1.));
	vec3 col=pale*(mix(.40,.74,smoothstep(0.,.1,power))+.20*power);
	vec3 soaked=hue*(.15+1.24*lum);
	col=mix(col,soaked,reach*.94);
	col+=hue*core*(.10+1.05*power);
	// bright ridges, about 1.5 px wide at any distance
	float px=max(fwidth(UV.x),.0005);
	float ridge=1.-smoothstep(.010,.010+px*1.4,UV.x);
	vec3 rim=mix(vec3(.80,.84,.86),mix(hue,vec3(1.),.52),reach);
	col=mix(col,rim,ridge*(.16+.50*power)*(.25+.75*UV2.x)*(1.-COLOR.g));
	col+=hue*burst*(.10+.16*face);
	// rock bed: dark neutral stone, lit by the roots
	vec3 rock=mix(vec3(.026,.030,.036),vec3(.088,.098,.106),tone)*sky_fill+hue*root*root*(.05+.62*power+.2*burst);
	col=mix(col,rock,COLOR.g);
	ALBEDO=clamp(col,vec3(0.),vec3(.86));
}
