shader_type spatial;
render_mode unshaded,shadows_disabled;
// Glowing body in the faction colour: saturated rim, lighter hot middle. One material for all owners.
instance uniform vec4 faction : source_color = vec4(0.,.75,.86,1.);
instance uniform float glow = 0.;   // 0 off .. 1 full
void fragment(){
	float face=clamp(dot(normalize(NORMAL),normalize(VIEW)),0.,1.);
	float power=clamp(glow,0.,1.2);
	vec3 hue=faction.rgb;
	vec3 hot=mix(hue,sqrt(max(hue,vec3(0.))),.28);   // brighter without turning pastel
	vec3 lit=mix(hue*.60,hot*1.75,smoothstep(.15,.95,face))*power;
	vec3 off=mix(vec3(.030,.036,.042),vec3(.055,.064,.072),face);
	ALBEDO=min(mix(off,vec3(0.),min(power,1.))+lit,vec3(1.75));   // above 1 only in the own channel of the colour: soft halo, no white
}
