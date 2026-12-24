shader_type spatial;
// Old steel of the objects with buffs. The paint of building.gdshader, weathered: rust from below and under the edges, dust on top.
// Atlas alpha: 1 paint, 0.5 trim in the colour of whoever has it, 0 lamp.
global uniform vec3 sky_fill;
global uniform float sky_night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D occlusion : filter_linear_mipmap, repeat_disable;
instance uniform vec4 trim : source_color = vec4(.7,.72,.72,1.);
instance uniform vec4 hue : source_color = vec4(.9,.95,1.,1.);
instance uniform float glow = 0.;
varying vec3 at;
varying vec3 up;
float hash(vec3 p){p=fract(p*.3183+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float noise(vec3 p){
	vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),f.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),f.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex(){at=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;up=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}
void fragment(){
	vec4 texel=texture(atlas,UV);
	float ao=texture(occlusion,UV2).r;
	float lamp=1.-smoothstep(.08,.30,texel.a);
	float mask=(1.-smoothstep(.10,.32,abs(texel.a-.5)))*(1.-lamp);
	vec3 paint=trim.rgb*clamp(texel.g*1.52,.12,1.05);
	vec3 sheet=mix(texel.rgb,paint,mask);
	// long stains run down, broad patches lie across
	float broad=noise(at*vec3(1.1,.8,1.1))*.6+noise(at*vec3(3.1,1.9,3.1)+7.)*.4;
	float run=noise(at*vec3(5.5,.55,5.5)+3.);
	float rust=smoothstep(.56,.70,broad*.62+run*.38+(1.-ao)*.16)*(1.-mask*.75);
	vec3 brown=mix(vec3(.36,.150,.058),vec3(.56,.27,.10),run);
	sheet=mix(sheet,brown*(.55+.6*texel.g),rust*.82);
	sheet=mix(sheet,vec3(.62,.55,.42)*texel.g,smoothstep(.55,1.,up.y)*.22*(1.-mask));
	sheet*=mix(.42,1.,ao);
	float v=clamp(texel.r,0.,1.);
	vec3 off=vec3(.018,.040,.050)*(.45+v);
	ALBEDO=mix(sheet*mix(1.,.72,mask)*vec3(.724,.689,.604),vec3(.02,.05,.06),lamp);
	EMISSION=mix(sheet*mix(vec3(.375,.327,.278),vec3(.54),mask)*mix(.62,1.,ao)*sky_fill,off*sky_fill+hue.rgb*v*glow*1.25*(1.+.7*sky_night),lamp);
	ROUGHNESS=.80;
	SPECULAR=.08;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}
