shader_type canvas_item;
render_mode unshaded;
// A word of the menu and the strip of light under it. They belong to a plane of the hall, but are drawn over the picture in the
// true pixels of the screen: "back" leads from a pixel to the place on that plane, so slant and perspective are exact while the
// edges are worked out for this very screen.
uniform sampler2D word:filter_linear_mipmap_anisotropic,repeat_disable;   // white letters, the shape in alpha
uniform vec4 box;                 // where the picture of the word lies on the plane: left, top, width, height
uniform mat3 back;
uniform vec2 corner;              // of this rectangle on the screen, pixels
uniform vec2 size;
uniform vec3 coat:source_color=vec3(.4,.8,.3);
uniform float heat=0.;            // pointed at
uniform float show=1.;
uniform float strip=1.75;         // half of the length of the strip
uniform vec2 rail=vec2(.12,-.385);   // the middle of the strip
float line(vec2 p,vec2 h,float r){
	vec2 q=abs(p)-h+r;
	float d=length(max(q,0.))+min(max(q.x,q.y),0.)-r;
	float w=max(length(vec2(dFdx(d),dFdy(d))),1e-5);
	return smoothstep(.85*w,-.85*w,d);
}
void fragment(){
	vec3 q=back*vec3(corner+UV*size,1.);
	vec2 p=q.xy/q.z;
	vec2 uv=vec2(p.x-box.x,box.y-p.y)/box.zw;
	float in_=step(0.,uv.x)*step(uv.x,1.)*step(0.,uv.y)*step(uv.y,1.);
	float ink=textureGrad(word,uv,dFdx(uv)*.8,dFdy(uv)*.8).a*in_;
	float soft=(textureLod(word,uv+vec2(0.,-.012),4.).a+textureLod(word,uv+vec2(0.,-.02),5.).a)*.5*in_;
	vec2 s=p-rail;
	float light=line(s,vec2(strip,.019+.008*heat),.019);
	float foot=line(s+vec2(0.,.034),vec2(strip,.026),.02);
	float glow=heat*exp(-abs(s.y)*13.)*smoothstep(strip+.25,strip-.3,abs(s.x));
	// from the back to the front: shade, glow, strip, letters
	vec4 c=vec4(.008,.016,.026,max(min(1.,soft*1.25)*.62,foot*.55));
	vec3 bright=mix(coat,vec3(1.),.5);
	float g=clamp(max(glow*.55,soft*heat*.85),0.,1.);
	c=vec4(mix(c.rgb,coat,g/max(g+c.a*(1.-g),.001)),g+c.a*(1.-g));
	vec3 l=mix(coat*.80,bright,heat);
	c=vec4(mix(c.rgb,l,light),max(c.a,light));
	vec3 t=mix(vec3(.945,.975,.985),mix(vec3(1.),coat,.10),heat);
	c=vec4(mix(c.rgb,t,ink),max(c.a,ink));
	COLOR=vec4(c.rgb,c.a*show);
}
