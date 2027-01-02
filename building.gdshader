shader_type spatial;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
global uniform float sky_night;
// Shared by every building. Paint response copied from enamel.gdshader (Harvester, Builder).
// Atlas alpha: 1 paint, 0.5 faction colour, 0 lamp. UV2: baked occlusion of this building.
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D occlusion : filter_linear_mipmap, repeat_disable;
instance uniform vec4 faction : source_color, instance_index(1) = vec4(.0,.75,.86,1.);
instance uniform vec4 plate : source_color, instance_index(12) = vec4(.0,.75,.86,1.);   // the paint of the side, Tank.OWN_SIDES; `faction` is its light
instance uniform float glow : instance_index(2) = .18;  // 0 no energy, .18 standby, 1 production
instance uniform float mood : instance_index(5) = 0.;  // -1 held back: almost asleep .. 1 driven: warm lamps, quick breath
void fragment(){
    vec4 texel=texture(atlas,UV);
    float ao=texture(occlusion,UV2).r;
    float lamp=1.-smoothstep(.08,.30,texel.a);
    float mask=(1.-smoothstep(.10,.32,abs(texel.a-.5)))*(1.-lamp);
    vec3 paint=plate.rgb*clamp(texel.g*1.52,.12,1.05);
    float coat=smoothstep(.19,.48,texel.r)*smoothstep(.20,.45,texel.b/max(texel.r,.02));
    vec3 sheet=mix(texel.rgb+max(vec3(0.),vec3(.99,.95,.812)-texel.rgb)*coat*.756,paint,mask);
    sheet*=mix(.42,1.,ao);
    sheet*=1.-.33*mask*max(-mood,0.);        // held back: the stripes of the side fade by a third
    float v=clamp(texel.r,0.,1.);
    float power=clamp(glow,0.,1.2);
    power*=mix(1.+max(mood,0.)*(.30+.26*sin(TIME*4.4)),.20+.07*sin(TIME*.8),max(-mood,0.));
    vec3 lit=mix(mix(faction.rgb,vec3(1.),.08*v),vec3(1.05,.56,.13),clamp(mood,0.,1.)*.92)*v*power*1.36;
    vec3 off=vec3(.018,.050,.064)*(.45+v);
    ALBEDO=mix(sheet*mix(1.,.72,mask)*vec3(.724,.689,.604),vec3(.02,.05,.06),lamp);
    EMISSION=mix(sheet*mix(vec3(.375,.327,.278),vec3(.54),mask)*mix(.62,1.,ao)*sky_fill,off*sky_fill+lit*(1.+.9*sky_night),lamp);
    ROUGHNESS=.77;
    SPECULAR=.08;
}
void light(){
    float cosine=max(dot(NORMAL,LIGHT),0.);
    DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}
