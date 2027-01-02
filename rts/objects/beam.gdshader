shader_type spatial;
render_mode unshaded,blend_add,depth_draw_never,shadows_disabled,cull_disabled,fog_disabled;
// The light over the one point in the middle of a map: a quiet pillar that is seen over woods and cliffs from half the map away.
// A single sheet turned to the camera; brighter and wider as the camera goes farther. hue, level, power: as the lamp of the beacon.
global uniform float sky_night;
instance uniform vec4 hue : source_color = vec4(.80,.92,1.,1.);
instance uniform float power = 1.;
uniform float tall = 30.;
uniform float wide = 2.6;
varying float far;
void vertex(){
	float metre=PROJECTION_MATRIX[1][1]*.5*1080.;        // dots in a metre, the camera has no perspective
	far=1.-smoothstep(8.,26.,metre);
	float w=max(wide,26./metre);
	vec3 o=MODEL_MATRIX[3].xyz+vec3(0.,(UV.y<.5?1.:0.)*tall,0.)+INV_VIEW_MATRIX[0].xyz*(UV.x-.5)*2.*w;
	POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(o,1.);
}
void fragment(){
	float x=abs(UV.x-.5)*2.;
	float y=1.-UV.y;
	float body=pow(1.-x,2.6)*.50+exp(-x*x*90.)*.75;
	float fade=smoothstep(0.,.05,y)*pow(1.-y,1.5);
	float breath=.90+.10*sin(TIME*.9+y*5.);
	ALBEDO=hue.rgb*body*fade*breath*power*mix(.42,.85,far)*mix(1.,.72,sky_night);
}
