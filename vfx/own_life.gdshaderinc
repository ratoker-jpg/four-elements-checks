// The bumps that wheels, arms and links of our own tanks feel. By the place in the world, so everything over one spot agrees.
const float BUMP=8.;              // the highest bump in units of the models: 5 cm
uniform vec2 ride=vec2(147.,41.);  // x of the line the wheels ride on, half the way between the two wheels of an arm; a hull with its own says so in its .json
float bump(vec2 p,float rough){
	float n=sin(p.x*5.1+p.y*2.3)*.55+sin(p.y*7.7-p.x*3.9+1.7)*.45;
	return BUMP*rough*max(n,-.15);
}
uniform vec2 axis=vec2(0.);        // height and depth of the axle an own gun tilts on; 0: the middle of the ring, as the game reckons the shot
uniform vec4 line=vec4(0.);        // the open belt from above: x of its straight run, end of the run (depth), radius of the bend, step between two rounds
uniform float line_long=1.;        // its whole length
uniform float line_from=0.;        // depth of its beginning in the box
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
// A round on its belt stands across the way: forward out of the box, a quarter of a turn, across into the drum.
void way(float s,out vec2 p,out vec2 e){
	float a=line_from-line.y;
	float b=line.z*PI*.5;
	if(s<a){p=vec2(line.x,-line_from+s);e=vec2(1.,0.);}
	else if(s<a+b){float q=(s-a)/line.z;e=vec2(cos(q),sin(q));p=vec2(line.x-line.z,-line.y)+line.z*e;}
	else{p=vec2(line.x-line.z-(s-a-b),-line.y+line.z);e=vec2(0.,1.);}
}
vec2 carry(vec2 q,vec2 e,vec2 f){return f*dot(q,e)+vec2(-f.y,f.x)*dot(q,vec2(-e.y,e.x));}
void roll(inout vec3 v,inout vec3 n,inout vec3 t,vec2 c,float a){
	mat2 m=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
	v.xy=c+m*(v.xy-c);
	n.xy=m*n.xy;
	t.xy=m*t.xy;
}
// The machinery of a gun with turning barrels. work: turn of the barrels, way of the belt in rounds, clock of the cases (one flight = 1), the clock when the fire stopped.
const float FLIGHT=.5;             // seconds a case is in the air
void gun_work(vec4 part,vec4 work,float mark,inout vec3 v,inout vec3 n,inout vec3 t){
	int kind=int(part.x+.5);
	if(kind==15) roll(v,n,t,part.yz,work.x);
	if(kind==16) roll(v,n,t,part.yz,-work.x*42./11.);                       // 42 teeth drive 11
	if(kind==17){
		float side=v.x<0.?-1.:1.;
		vec2 p;
		vec2 e;
		vec2 q;
		vec2 f;
		float s=mark*line_long;
		way(s,p,e);
		way(s+fract(work.y)*line.w,q,f);
		vec2 m=q+carry(vec2(v.x*side,-v.z)-p,e,f);
		v.xz=vec2(m.x*side,-m.y);
		m=carry(vec2(n.x*side,-n.z),e,f);
		n.xz=vec2(m.x*side,-m.y);
		m=carry(vec2(t.x*side,-t.z),e,f);
		t.xz=vec2(m.x*side,-m.y);
	}
	if(kind==18){
		float side=v.x<0.?-1.:1.;
		vec3 c=vec3(part.y*side,part.zw);
		if(work.z<=0.){if(mark>.1) v=c-vec3(side*7.,0.,0.);}                  // between bursts one case lies on the lip, the others wait inside, a point each
		else{
			float age=fract(work.z-mark);
			float born=work.z-age;
			if(born<-.001||born>work.w) v=c-vec3(side*7.,0.,0.);
			else{
				float luck=fract(sin(floor(born*3.+.5)*12.99+side)*43758.5);
				float s=age*FLIGHT;
				vec3 q=v-c;
				roll(q,n,t,vec2(0.),-side*s*(9.+9.*luck));
				turn(q,n,t,vec2(0.),s*(luck-.5)*16.);
				v=c+q*(1.-smoothstep(.9,1.,age))+vec3(side*(300.+90.*luck)*s,(150.+50.*luck)*s-817.*s*s,(luck-.35)*90.*s);      // 817: half of the fall of a stone in units of the models
			}
		}
	}
}
// Everything that moves on an own model. clock: turn of the fans. part: kind, pivot; mirrored: left twin; phase: way of the track, 0..1 of a link.
void own_move(vec4 part,bool mirrored,float gun,vec2 belt,vec4 life,mat4 model,float lev,float clock,inout vec3 v,inout vec3 n,inout vec3 t){
	int kind=int(part.x+.5);
	float side=mirrored?-1.:1.;
	if(gun<.5&&kind>0){
		float phase=fract(side<0.?belt.x:belt.y);
		float rough=life.x;
		vec2 at=part.zw;
		if(kind<=2) turn(v,n,t,at,-phase*PI*.25);                          // eight spokes: one link of way is one spoke
		if(kind==14) turn(v,n,t,at,-phase*PI/6.);                          // twelve spokes, links of 18.8 units
		if(kind>=19){                                                     // ten spokes, links of 16.4 units; each wheel by its own radius
			float turns=round((part.x-float(kind))*1000.);                  // spokes it passes in 64 links, written by tank.gd: the way wraps at 64 links, so no jump
			turn(v,n,t,at,turns>0.?-mod(side<0.?belt.x:belt.y,64.)*turns*PI*.2/64.:-phase*PI*.2);
		}
		if(kind==19) v.y+=bump((model*vec4(part.y*side,0.,at.y,1.)).xz,rough);
		if(kind==1||kind==14) v.y+=bump((model*vec4(part.y*side,0.,at.y,1.)).xz,rough);
		if(kind==3){                                                      // an arm hangs on the axles of its two wheels
			float a=bump((model*vec4(ride.x*side,0.,at.y-ride.y,1.)).xz,rough);
			float b=bump((model*vec4(ride.x*side,0.,at.y+ride.y,1.)).xz,rough);
			v.y+=mix(a,b,clamp((v.z-at.y+ride.y)/(2.*ride.y),0.,1.));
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
		if(kind==13){                                                     // a leaf over the closed track hangs by its upper edge and is pushed out from below
			float a=bump((model*vec4(147.*side,0.,at.y,1.)).xz,rough);
			v.x+=side*max(a,0.)*.36*clamp((at.x-v.y)/52.,0.,1.);
			v.y+=a*.22;
		}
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
		if(axis==vec2(0.)) turn(v,n,t,axis,seen*(1.-lev)-life.x);
		else{turn(v,n,t,axis,seen*(1.-lev));turn(v,n,t,vec2(0.),-life.x);}      // up and down on its own axle
	}
}
