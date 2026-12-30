// The paint of the the reference game tanks in the colours of our own models (Tank.OWN_SIDES), brief 312. One sheet, the green one, serves all four sides:
// its green panels say where the paint of the side goes, everything else on the sheets of the four sides is the same to the point.
// Hulls are painted from above, as our own: the roof and the slopes in the colour, the sides and the skirts stay light. Guns keep
// light armour with panels of the colour. Metal, tracks and dark places are left alone.
global uniform float sky_night;
uniform vec3 team : source_color = vec3(1.);      // Tank.OWN_SIDES
uniform float gun = 0.;
// up: how much the face looks up, 0..1. laid.x: a panel of the side (vfx/skin.gdshader keeps its drawing off them), laid.y: all that carries
// the colour: it does not mirror the sky as metal does, or the deep green turns grey.
vec3 side_coat(vec3 c,float up,out vec2 laid){
 vec3 dye=team*(1.+.6*sky_night*(1.-smoothstep(.02,.20,dot(team,vec3(.3,.6,.1)))));      // the deep green is not black under the moon
 float most=max(c.r,max(c.g,c.b));
 float side=smoothstep(.10,.34,(c.g-max(c.r,c.b))/max(c.g,.001))*smoothstep(.008,.03,c.g);
 float armour=smoothstep(.12,.30,most)*smoothstep(.10,.24,(c.r-c.b)/max(c.r,.001))*(1.-side);      // cream; metal is grey
 float t=most/.62;                                      // 1 on clean armour, less in the joints, more on bare edges
 vec3 bare=min(dye*1.7+.035,vec3(1.));                    // the same colour lighter, as the bare edges of our own
 vec3 roof=mix(dye*1.22*min(pow(t,1.6),1.25)+.004,bare,smoothstep(1.16,1.5,t));
 float p=c.g/.34;
 vec3 panel=dye*mix(.30,1.,smoothstep(.05,.75,p))*.92;
 float dyed=armour*mix(.92*smoothstep(.12,.55,up),.0,gun);
 laid=vec2(side,max(side,dyed));
 return mix(mix(c,roof,dyed),panel,side);
}
