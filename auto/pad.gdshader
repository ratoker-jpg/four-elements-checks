shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Levelled earth of a building plot with a chalk outline. It lies on the ground around every building of the battle.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
instance uniform float chalk = 1.;
instance uniform float strength = 1.;
varying vec2 at;
void vertex(){ at=VERTEX.xz; }
void fragment(){
 float n=texture(grain,at*.045).r;
 float m=texture(grain,at*.17+.3).r;
 float edge=max(abs(at.x),abs(at.y));
 float round_edge=mix(edge,length(at)*.86,.45);
 float a=1.-smoothstep(4.5,5.7,round_edge+(n-.5)*2.4);
 ALBEDO=mix(vec3(.43,.275,.13),vec3(.60,.42,.22),clamp(n*.6+m*.55-.1,0.,1.));
 float line=step(abs(edge-4.1),.07)*step(.42,fract((at.x+at.y)*.55));
 line*=chalk*smoothstep(.25,.5,m);
 ALBEDO=mix(ALBEDO,vec3(.80,.77,.66),line*.8);
 ROUGHNESS=1.;
 SPECULAR=0.;
 ALPHA=a*strength;
}
