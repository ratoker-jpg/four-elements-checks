shader_type spatial;
render_mode cull_disabled;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
// A building that is still being made: the paint of building.gdshader, cut by the layer in work and by the floor of the mould.
// What is seen inside the cut is filled flat, hot next to the head and dull behind it.
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D occlusion : filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool detailed = false;   // a model of blender/fine.py: the paint of fine.gdshaderinc, without its shine
instance uniform vec4 plate : source_color, instance_index(12) = vec4(.0,.75,.86,1.);   // as in fine.gdshaderinc
instance uniform vec4 faction : source_color, instance_index(1) = vec4(.0,.75,.86,1.);
instance uniform float glow : instance_index(2) = 0.;
uniform mat4 to_site;            // world -> the building
uniform vec2 along = vec2(1.,0.);// the way of the head
uniform float low = 1e3;         // everything under it is finished
uniform float high = 1e3;        // top of the layer in work
uniform float edge = 0.;         // where the head is
uniform float way = 1.;          // +1 or -1, the direction of this pass
uniform float heat = 1.;          // of the cut and of the fresh coat, 0 cold
uniform float under = -1e3;      // the layer before: its bottom, where its pass ended, what is left of its heat
uniform float last = 0.;
uniform float ember = 0.;
uniform float seam = 0.;         // repair: half width of the coat, its row
uniform vec2 seam_dir = vec2(1.,0.);
uniform float seam_at = 0.;
uniform float seam_top = 0.;     // the coat lies on the skin, not on the floor under the roof
uniform float mould = -1e3;      // world height of the mould the part is drawn from
uniform vec3 hot : source_color = vec3(1.,.55,.16);
uniform vec3 solid : source_color = vec3(.33,.34,.35);
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec3 p=(to_site*vec4(world,1.)).xyz;
	float behind=way*(edge-dot(p.xz,along));
	if(world.y<mould || p.y>high || (p.y>low && behind<0.)) discard;
	if(!FRONT_FACING && low>1e2) discard;   // a whole building is seen from outside only
	vec4 texel=texture(atlas,UV);
	float ao=texture(occlusion,UV2).r;
	float lamp=1.-smoothstep(.08,.30,texel.a);
	float mask=(1.-smoothstep(.10,.32,abs(texel.a-.5)))*(1.-lamp);
	vec3 paint=faction.rgb*clamp(texel.g*1.52,.12,1.05);
	float coat=smoothstep(.19,.48,texel.r)*smoothstep(.20,.45,texel.b/max(texel.r,.02));
	vec3 sheet=mix(texel.rgb+max(vec3(0.),vec3(.99,.95,.812)-texel.rgb)*coat*.756,paint,mask);
	if(detailed){
		mask=texture(occlusion,UV2).a;
		lamp=1.-smoothstep(.10,.40,texel.a+mask);
		sheet=mix(texel.rgb*1.16,plate.rgb*clamp(texel.g*1.62,.0,1.22),mask);
		vec2 q=texture(relief,UV).rg*2.-1.;
		if(FRONT_FACING) NORMAL=normalize(TANGENT*q.x+BINORMAL*q.y+NORMAL*sqrt(max(0.,1.-dot(q,q))));
	}
	sheet*=mix(.42,1.,ao);
	float old=max(way*(dot(p.xz,along)-last),0.);        // that pass went the other way
	float burn=p.y>low ? exp(-behind*1.5)*heat : (p.y>under ? exp(-old*1.5)*ember*heat : 0.);
	if(seam>0. && behind>0.) burn=.8*heat*exp(-behind*1.3)*smoothstep(seam,seam-.2,abs(dot(p.xz,seam_dir)-seam_at))*smoothstep(2.0,.7,seam_top-p.y);
	burn=max(burn,exp(-max(world.y-mould,0.)*2.6));
	vec3 off=vec3(.018,.050,.064)*(.45+clamp(texel.r,0.,1.));
	ALBEDO=mix(sheet*mix(1.,.72,mask)*vec3(.724,.689,.604),vec3(.02,.05,.06),lamp);
	EMISSION=mix(sheet*mix(vec3(.375,.327,.278),vec3(.54),mask)*mix(.62,1.,ao)*sky_fill,off*sky_fill+vec3(.035,.80,.96)*clamp(texel.r,0.,1.)*clamp(glow,0.,1.2)*1.36,lamp)+hot*burn*.95;
	if(!FRONT_FACING){
		// the point of the cut in front of this inner face
		vec3 eye=(INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz;
		float top=behind>0. ? min(high,1e2) : min(low,1e2);
		vec3 cut=p+(to_site*vec4(eye,0.)).xyz*max(0.,(top-p.y)/max(eye.y,.05));
		float back=way*(edge-dot(cut.xz,along));
		float warm=behind>0. ? exp(-max(back,0.)*.75) : exp(-max(way*(dot(cut.xz,along)-last),0.)*.75)*ember;
		warm*=heat;
		float rib=step(.82,fract(dot(cut.xz,vec2(1.,1.))*1.6));
		ALBEDO=vec3(0.);
		EMISSION=mix(solid*(1.-.28*rib)*sky_fill,hot*1.15,warm);
	}
	ROUGHNESS=.77;
	SPECULAR=.08;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}
