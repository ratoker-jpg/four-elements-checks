shader_type spatial;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
// Construction parts. Lighting response is copied from enamel.gdshader, so the
// frame and the vehicle match. Panel lines come from the box dimensions, no UVs.
uniform vec3 tone : source_color = vec3(1.);
uniform vec4 faction : source_color = vec4(1.);
uniform float mask = 0.;
instance uniform vec3 dims = vec3(1.);
varying vec3 spot;
varying vec3 side;
float hash(vec3 p){return fract(sin(dot(p,vec3(12.99,78.23,37.72)))*4375.85);}
float noise(vec3 p){
    vec3 i=floor(p),f=fract(p);
    f=f*f*(3.-2.*f);
    vec4 a=vec4(hash(i),hash(i+vec3(1,0,0)),hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)));
    vec4 b=vec4(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)));
    vec4 c=mix(a,b,f.z);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}
void vertex(){
    spot=VERTEX;
    side=abs(NORMAL);
}
void fragment(){
    // Distance to both pairs of face edges, metres. The axis along the normal is skipped.
    vec3 away=max(dims*.5-abs(spot),vec3(0.))+step(vec3(.5),side)*9.;
    float edge=min(away.x,min(away.y,away.z));
    float far=away.x+away.y+away.z-edge-max(away.x,max(away.y,away.z));
    vec3 span=dims+step(vec3(.5),side)*9.;
    float narrow=min(span.x,min(span.y,span.z));
    float px=clamp(max(fwidth(spot.x),max(fwidth(spot.y),fwidth(spot.z))),.0005,.05);
    float grain=noise(spot*31.+dims*17.);
    float fine=1.-smoothstep(.003,.012,px);
    vec3 texel=tone;
    texel*=1.-exp(-edge/.030)*(.16+.20*grain);
    texel*=1.+(grain-.5)*.07;
    texel*=1.+.22*(1.-smoothstep(.006,.006+px*1.5,edge));
    // Inset sheet joint and a fastener in each corner of the wide faces.
    float wide=smoothstep(.10,.12,narrow)*(1.-mask);
    float seam=1.-smoothstep(.0025,.0025+px*1.3,abs(edge-.024));
    float bolt=1.-smoothstep(.008,.008+px*1.3,length(vec2(edge,far)-vec2(.045)));
    texel*=1.-wide*mix(.28,.55,fine)*max(seam,bolt);
    texel=clamp(texel,vec3(0.),vec3(1.));
    vec3 paint=faction.rgb*clamp(texel.g*1.52,.12,1.05);
    float coat=smoothstep(.19,.48,texel.r);
    vec3 sheet=mix(texel+max(vec3(0.),vec3(.99,.95,.812)-texel)*coat*.756,paint,mask);
    ALBEDO=sheet*mix(1.,.72,mask)*vec3(.724,.689,.604);
    EMISSION=sheet*mix(vec3(.375,.327,.278),vec3(.54),mask)*sky_fill;
    ROUGHNESS=.77;
    SPECULAR=.08;
}
void light(){
    float cosine=max(dot(NORMAL,LIGHT),0.);
    DIFFUSE_LIGHT+=ALBEDO*min(LIGHT_COLOR/PI*cosine*.86,vec3(.64,.66,.68))*ATTENUATION;
}
