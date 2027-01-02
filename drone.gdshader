shader_type spatial;
// The repair drone. Paint, metal and lamps answer to the light by the same numbers as the headquarters of the first tier (fine.gdshaderinc, brief 252), for the two
// hang side by side; no wear, no wound: a drone is always clean. Sheets: blender/drone/paint.py.
global uniform vec3 sky_fill;      // the hours of the match (rts/sky.gd), 1 by day
global uniform float sky_night;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;       // alpha: 0 lamp, its red is how bright
uniform sampler2D orm : filter_linear_mipmap_anisotropic, repeat_disable;                       // shade, roughness, metal, colour of the side
instance uniform vec4 faction : source_color, instance_index(1) = vec4(.0,.75,.86,1.);          // light of the side, Structure.coat
instance uniform float glow : instance_index(2) = .8;                                           // 0 shot down
instance uniform vec4 plate : source_color, instance_index(12) = vec4(.0,.75,.86,1.);           // paint of the side, Tank.OWN_SIDES
varying float rough;
varying vec3 mirror;
void fragment(){
	vec4 texel=texture(atlas,UV);
	vec4 o=texture(orm,UV);
	vec3 n=NORMAL;
	float ao=o.r;
	float mask=o.a;
	float metal=o.b;
	float lamp=1.-smoothstep(.25,.75,texel.a);
	vec3 sheet=mix(texel.rgb*1.24,plate.rgb*clamp(texel.g*1.84,.0,1.22),mask*(1.-lamp))*vec3(.735,.699,.650);
	sheet=mix(sheet,sheet*vec3(1.,1.02,1.08),metal);
	vec3 up=(INV_VIEW_MATRIX*vec4(n,0.)).xyz;
	float v=clamp(texel.r,0.,1.);
	float power=clamp(glow,0.,1.2);
	vec3 glass=mix(faction.rgb,mix(faction.rgb,vec3(1.),.08),smoothstep(.35,1.,v));
	vec3 lit=glass*(.10+v)*power*2.3;
	vec3 off=faction.rgb*.045*(.35+v)+.012;
	vec3 back=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	rough=mix(o.g,.12,lamp);
	mirror=mix(vec3(.045),sheet*1.25+.08,metal)*(1.-.6*mask);      // the colour of the side is not washed out by the sun
	float rim=pow(1.-clamp(dot(n,VIEW),0.,1.),5.);
	vec3 sky=mix(vec3(.10,.115,.07),vec3(.62,.72,.86),smoothstep(-.25,.65,back.y));      // meadow below, sky above
	vec3 shine=sky*(mirror+(1.-mirror)*rim*.5)*(1.-.72*rough)*ao*(1.-.65*mask);
	float open=mix(.40,1.,ao);
	ALBEDO=mix(sheet*open*(1.-.55*metal)*mix(1.,.80,mask),vec3(.02,.05,.06),lamp);
	EMISSION=mix(sheet*open*open*mix(vec3(.50,.47,.45),vec3(.62),mask)*mix(.66,1.12,up.y*.5+.5)*sky_fill,off*sky_fill+lit*(1.+.9*sky_night),lamp)+shine*sky_fill;
	ROUGHNESS=1.;
	SPECULAR=0.;
}
void light(){
	float cosine=max(dot(NORMAL,LIGHT),0.);
	vec3 beam=min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
	DIFFUSE_LIGHT+=ALBEDO*beam;
	float a=rough*rough;
	float h=max(dot(NORMAL,normalize(LIGHT+VIEW)),0.);
	float d=h*h*(a*a-1.)+1.;
	SPECULAR_LIGHT+=mirror*beam*min(a*a/(4.*d*d*max(a,.05)),3.2);
}
