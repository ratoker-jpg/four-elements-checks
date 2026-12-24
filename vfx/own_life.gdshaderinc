// The bumps that wheels, arms and links of our own tanks feel. By the place in the world, so everything over one spot agrees.
const float BUMP=8.;              // the highest bump in units of the models: 5 cm
float bump(vec2 p,float rough){
	float n=sin(p.x*5.1+p.y*2.3)*.55+sin(p.y*7.7-p.x*3.9+1.7)*.45;
	return BUMP*rough*max(n,-.15);
}
const float DIP=.04363;           // 2.5 degrees: lower than that the barrel would cut the hull. The same number in tank.gd
void turn(inout vec3 v,inout vec3 n,inout vec3 t,vec2 at,float a){
	mat2 m=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	v.yz=at+m*(v.yz-at);
	n.yz=m*n.yz;
	t.yz=m*t.yz;
}
// A fan lying flat: pivot x and z, the clock of the machine.
void spin(inout vec3 v,inout vec3 n,inout vec3 t,vec2 at,float x,float side,float clock){
	float a=clock*side;
	mat2 m=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	vec2 c=vec2(x*side,at.y);
	v.xz=c+m*(v.xz-c);
	n.xz=m*n.xz;
	t.xz=m*t.xz;
}
// Everything that moves on an own model. clock: turn of the fans. part: kind, pivot; mirrored: left twin; phase: way of the track, 0..1 of a link.
void own_move(vec4 part,bool mirrored,float gun,vec2 belt,vec4 life,mat4 model,float lev,float clock,inout vec3 v,inout vec3 n,inout vec3 t){
	int kind=int(part.x+.5);
	float side=mirrored?-1.:1.;
	if(gun<.5&&kind>0){
		float phase=fract(side<0.?belt.x:belt.y);
		float rough=life.x;
		vec2 at=part.zw;
		if(kind==16){                                                     // a big wheel turns by a twelfth with every link and feels the ground as the others
			turn(v,n,t,at,-phase*PI/6.);
			v.y+=bump((model*vec4(part.y*side,0.,at.y,1.)).xz,rough);
		}
		if(kind==14||kind==15){                                           // the long arm of the big wheel swings on its bolt, 127 behind the axle; the spring gives way
			float axle=kind==14?at.y-127.:at.y-46.;
			float a=bump((model*vec4(106.*side,0.,axle,1.)).xz,rough);
			v.y+=a*(kind==14?clamp((at.y-v.z)/127.,-.1,1.1):clamp((at.x-v.y)/41.,0.,1.));
		}
		if(kind<=2) turn(v,n,t,at,-phase*PI*.25);                          // eight spokes: one link of way is one spoke
		if(kind==1) v.y+=bump((model*vec4(part.y*side,0.,at.y,1.)).xz,rough);
		if(kind==3){                                                      // an arm hangs on the axles of its two wheels
			float a=bump((model*vec4(147.*side,0.,at.y-41.,1.)).xz,rough);
			float b=bump((model*vec4(147.*side,0.,at.y+41.,1.)).xz,rough);
			v.y+=mix(a,b,clamp((v.z-at.y+41.)/82.,0.,1.));
		}
		if(kind==10){                                                     // the arm of the single wheel swings on its bolt in the hull
			float a=bump((model*vec4(147.*side,0.,at.y-43.,1.)).xz,rough);
			v.y+=a*clamp((at.y-v.z)/43.,0.,1.25);
		}
		if(kind==11){                                                     // and its spring gives way
			float a=bump((model*vec4(147.*side,0.,at.y-25.,1.)).xz,rough);
			v.y+=a*.58*clamp((at.x-v.y)/18.,0.,1.);
		}
		if(kind==12) spin(v,n,t,at,part.y,side,clock);
		float shake=rough*(.55*sin(life.y*1.9+part.w)+.45*sin(life.y*3.1+part.w*.7));
		if(kind==4) turn(v,n,t,at,.030*max(shake,0.));
		if(kind==5) turn(v,n,t,at,-.022*max(shake,0.));
		if(kind==6) v+=vec3(.5,.9,.4)*shake;
	}
	if(gun>.5){
		if(kind==12) spin(v,n,t,part.zw,part.y,1.,clock);
		if(kind==8) v.z+=life.y*42.;                                       // 25 cm back through the clamp
		if(kind==7){float up=clamp((v.y-part.z)/52.,0.,1.);v.xz+=life.zw*26.*up*up;}
		if(kind==9) turn(v,n,t,part.zw,-.10*min(length(life.zw),.6));
		float seen=max(life.x,-DIP);                                       // the barrel stops over the armour, the shot goes on by its own angle
		turn(v,n,t,vec2(0.),seen*(1.-lev)-life.x);
	}
}
