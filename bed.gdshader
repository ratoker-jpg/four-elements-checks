shader_type spatial;
// Rock of an ore bed, same look as rock.gdshader. UV.x: when this stone starts to go (0..1), UV.y: how deep it must sink.
// UV2: where it slumps.
instance uniform float sink = 0.;
void vertex(){
	float k=clamp((sink-UV.x)/.42,0.,1.);
	k=k*k*(1.6-.6*k);
	VERTEX.y-=k*UV.y;
	VERTEX.xz+=UV2*k;
}
void fragment(){
	vec3 c=clamp(COLOR.rgb,vec3(.015),vec3(.86));
	ALBEDO=mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(.04045,c));
	ROUGHNESS=1.;
	SPECULAR=0.;
}
