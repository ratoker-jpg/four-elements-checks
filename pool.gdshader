shader_type spatial;
render_mode unshaded;
// Liquid elements in the colour of the owner: slow rings, a wave when something drops in. UV.x round, UV.y from the middle.
global uniform vec3 sky_fill;
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
instance uniform float power = 0.;
instance uniform float stir = 0.;       // seconds of its own time
instance uniform float drop = 9.;       // seconds since something fell in
void fragment(){
	float d=UV.y;
	float a=UV.x*6.2831853;
	float swirl=.5+.5*sin(d*13.-stir*1.1+sin(a*2.+stir*.35)*1.2);
	float ring=exp(-pow((d-drop*.75)/.10,2.))*exp(-drop*1.6);
	vec3 deep=faction.rgb*.34;
	vec3 hot=mix(faction.rgb,sqrt(max(faction.rgb,vec3(0.))),.35);
	vec3 c=mix(deep,faction.rgb*.80,.35+.45*swirl*(1.-.4*d));
	vec3 off=mix(vec3(dot(c,vec3(.3,.5,.2))),c,.5)*.40*sky_fill;
	ALBEDO=mix(off,c*(.80+.35*power)+hot*ring*1.1,power)+hot*.10*smoothstep(.90,1.,d)*power;
}
