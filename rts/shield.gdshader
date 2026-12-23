shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,cull_back,shadows_disabled;
// Thin shell of a shield: clear in the middle, a bright rim, six-sided panes that show where it is hit. UV.x: 0 at a joint, 1 in the middle of a pane.
instance uniform vec4 tint : source_color = vec4(.2,.75,1.,1.);
instance uniform float power = 1.;       // 0 no shield
instance uniform float worn = 0.;        // 0 whole .. 1 about to burst
instance uniform vec4 hit_a = vec4(0.,1.,0.,9.);   // direction, seconds since
instance uniform vec4 hit_b = vec4(0.,1.,0.,9.);
instance uniform float burst = 0.;       // 0 .. 1 the shell flies apart
instance uniform float form = 1.;        // 0 .. 1 it closes over the machine: a bright edge runs up
varying vec3 dir;
varying vec3 round_;
void vertex(){
	dir=normalize(VERTEX);
	round_=normalize(mat3(MODEL_MATRIX)*dir);
	VERTEX*=1.+.34*burst;
}
float ripple(vec4 h){
	float d=acos(clamp(dot(dir,normalize(h.xyz+vec3(0.,1e-4,0.))),-1.,1.));
	float t=h.w;
	return exp(-d*d*9.)*exp(-t*5.)*1.5+exp(-pow((d-t*2.6)/.20,2.))*exp(-t*3.2)*.8;
}
void fragment(){
	vec3 n=normalize((VIEW_MATRIX*vec4(round_,0.)).xyz);
	float face=clamp(dot(n,normalize(VIEW)),0.,1.);
	float rim=pow(1.-face,2.6);
	float px=max(fwidth(UV.x),.0005);
	float line=1.-smoothstep(.030,.030+px*1.5,UV.x);
	float h=ripple(hit_a)+ripple(hit_b);
	vec3 hot=mix(tint.rgb,vec3(.85,.97,1.),.45);
	float edge_=form*1.35-.25-dir.y;
	float seam=exp(-pow(edge_/.10,2.))*(1.-step(1.,form));
	float a=.045+.52*rim+line*(.09+.12*worn+.65*h)+.55*h;
	a=a*mix(1.,smoothstep(-.04,.04,edge_),1.-step(1.,form))+seam*.75;
	float gone=smoothstep(burst*1.25-.25,burst*1.25,UV.y*.6+.4*fract(UV.y*7.3));   // pane by pane
	a*=mix(1.,gone,step(.001,burst))*(1.-burst*burst);
	ALBEDO=mix(tint.rgb*.95,hot*1.7,clamp(h+seam+line*.35+burst*.8,0.,1.));
	ALPHA=clamp(a*power+burst*(1.-burst)*line*.8*gone,0.,.85);
}
