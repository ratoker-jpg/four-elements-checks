shader_type spatial;
// The hours of the match (rts/sky.gd): painted light follows the real one. 1 by day.
global uniform vec3 sky_fill;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 float sky=smoothstep(-.32,.93,(INV_VIEW_MATRIX*vec4(reflect(-VIEW,NORMAL),0.)).y);
 ALBEDO=mix(vec3(.012,.036,.065),vec3(.07,.147,.21),sky);
 ALBEDO*=.58+.58*abs((INV_VIEW_MATRIX*vec4(NORMAL,0.)).x);
 EMISSION=ALBEDO*(.23+.32*sky);
 float stripe=smoothstep(.22,.32,sky)*(1.-smoothstep(.34,.52,sky));
 EMISSION+=vec3(.02,.043,.049)*stripe;
 // Dark seal and broken sky reflection across the windscreen facets.
 float frame=smoothstep(1.335,1.371,local.y)*(1.-smoothstep(1.651,1.68,local.y));
 float x=local.x+.66*local.z-.29*local.y;
 float pane=smoothstep(.03,.055,fract(x*2.7))*(1.-smoothstep(.35,.38,fract(x*2.7)));
 EMISSION=(EMISSION+vec3(.017,.028,.034)*pane*smoothstep(1.36,1.62,local.y))*frame*sky_fill;
 ALBEDO*=.43+.57*frame;
 ROUGHNESS=.24;
 METALLIC=.28;
}
