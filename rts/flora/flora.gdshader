shader_type spatial;
// Every plant wears this one material. Bark, stone and grass bring their colour in COLOR.rgb;
// foliage brings the tone of a stroke in COLOR.a and the row of its paint in UV2.x (rts/flora/ramps.png),
// a quarter more for needles and palm leaves: folded facets with hardly a brush on them.
uniform float time;
uniform sampler2D brush:repeat_enable,filter_linear_mipmap;
uniform sampler2D ramps:repeat_disable,filter_linear;
uniform sampler2DArray coat:repeat_enable,filter_linear_mipmap;      // baked rock, seen here as bark (rts/nature)
uniform float calm=0.;
uniform vec3 fold=vec3(0.);      // rts/flora/fold.gd: far from the wood the strokes that its lighter meshes lack lie drawn in
const float ROWS=14.;
varying float lit;
varying vec2 sweep;
void vertex(){
	VERTEX+=CUSTOM0.xyz*(CUSTOM0.w>2.5?fold.z:CUSTOM0.w>1.5?fold.y:fold.x);
	vec3 root=MODEL_MATRIX[3].xyz;
	float a=root.x*.31+root.z*.23;
	// one long stroke runs over many dabs: the light patches of a crown are brushed, not scaled
	sweep=vec2(VERTEX.x*.55+VERTEX.z*.75,VERTEX.y*.8-VERTEX.x*.45+VERTEX.z*.33)*.26+a;
	float k=.0011*VERTEX.y*VERTEX.y;
	// UV2.y: how loose the stroke hangs, its tip moves more than its root
	float f=UV2.y*.035*sin(time*2.3+a*3.+VERTEX.x*2.1+VERTEX.z*1.7);
	// built and stone things wear this paint too, the wind leaves them be: UV2.y -1 (Models.still of rts/dressing)
	if(UV2.y<0.){
		k=0.;
		f=0.;
	}
	VERTEX.x+=k*sin(time*1.5+a)+f;
	VERTEX.z+=k*.6*sin(time*1.1+a*1.7);
	VERTEX.y+=f*.6;
	// foliage casts its shadow from a little deeper, else strokes that lie close darken one another
	if(IN_SHADOW_PASS&&UV2.x>.5) VERTEX-=NORMAL*(fract(UV2.x)>.1?.08:.2);
	// the painter's light: upper left of the screen, whatever way the plant is turned
	lit=dot(normalize(mat3(MODEL_MATRIX)*NORMAL),vec3(-.78,.30,.1));
}
#ifdef HAZE
// country beyond the map fades into the sky colour; switched on only in the materials of apron.gd
uniform vec4 haze_box=vec4(0.,0.,1e6,1e6);
uniform vec3 haze:source_color=vec3(.616,.718,.788);
float haze_at(vec2 p){return haze_box.z>1e5?0.:smoothstep(6.,56.,length(max(abs(p-haze_box.xy)-haze_box.zw,vec2(0.))));}
#endif
void fragment(){
	vec3 c=COLOR.rgb;
	if(UV2.x>.5){
		float b=texture(brush,UV).r-.5;
		bool needles=fract(UV2.x)>.1;
		float t=COLOR.a+lit*.30+b*(needles?.10:.26);
		if(!needles) t+=(texture(brush,sweep).r-.5)*.24;
		c*=texture(ramps,vec2(clamp(t,.01,.99),(floor(UV2.x+.5)+.5)/ROWS)).rgb;
		// the tops of the crowns were bright yellow against a plain lawn
		c*=mix(vec3(1.),vec3(.84,.92,1.06),smoothstep(.52,.92,t)*calm);
	}else if(UV2.x>.2){
		vec4 plate=texture(coat,vec3(UV.y*.20,UV.x*.42,3.));        // its cracks run along the limb
		c*=mix(.56,1.44,smoothstep(.10,.90,plate.b))*(1.+lit*.35);
	}else if(UV.x!=0.||UV.y!=0.) c*=1.+(texture(brush,UV).r-.5)*.22;
	ALBEDO=pow(clamp(c,0.,1.),vec3(2.2));
	ROUGHNESS=1.;
	SPECULAR=0.;
#ifdef HAZE
	float far_off=haze_at((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xz);
	ALBEDO*=1.-far_off;
	EMISSION=haze*far_off;
#endif
}
