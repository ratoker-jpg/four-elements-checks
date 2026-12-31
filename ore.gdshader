shader_type spatial;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
varying float height;
void vertex(){height=VERTEX.y;}
void fragment(){
    vec3 tint=pow(clamp(COLOR.rgb,vec3(0.),vec3(1.)),vec3(2.2));
    float inner=1.-smoothstep(.0,1.12,height);
    ALBEDO=vec3(0.);
    EMISSION=min(tint*(.50+.34*clamp(dot(normalize(NORMAL),normalize(vec3(-.3,.8,.5))),0.,1.))+vec3(.03,.09,.12)*inner,vec3(.70,.80,.84))*mix(sky_fill,vec3(1.),.35);   // raw ore, like in the bucket but never white
    ROUGHNESS=.29;
    SPECULAR=.1;
}