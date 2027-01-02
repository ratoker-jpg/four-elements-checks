shader_type spatial;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
instance uniform float wetness : instance_index(2);
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform vec4 faction : source_color, instance_index(1);
instance uniform float chassis_y : instance_index(3);
varying float local_y;
void vertex(){local_y=(MODEL_MATRIX*vec4(VERTEX,1.)).y-chassis_y;}
void fragment(){
    vec4 texel=texture(atlas,UV);
    float mask=smoothstep(.10,.65,1.-texel.a);
    vec3 paint=faction.rgb*clamp(texel.g*1.52,.12,1.05);
    // Soft shoulder for sunlit paint. Keep wear and panel joints below the knee.
    float coat=smoothstep(.19,.48,texel.r);
    vec3 sheet=mix(texel.rgb+max(vec3(0.),vec3(.99,.95,.812)-texel.rgb)*coat*.756,paint,mask);
    ALBEDO=sheet*mix(1.,.72,mask)*vec3(.724,.689,.604);
    EMISSION=sheet*mix(vec3(.375,.327,.278),vec3(.54),mask)*sky_fill;
    float damp=wetness*(1.-smoothstep(.3,.72,local_y));
    ALBEDO*=1.-.44*damp;
    EMISSION*=1.-.48*damp;
    ROUGHNESS=.77-.45*damp;
    SPECULAR=.08;
}
void light(){
    float cosine=max(dot(NORMAL,LIGHT),0.);
    DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}