extends RefCounted
# A group on a road. One centre line for all, a lane of his own for each driver: the line is never left for a common point.
# Works in road coordinates: s metres along the line, off metres to the right of it.
const LOOK=.2
const GAP=1.3             # free metres nose to tail
const AIR=.35             # free metres between sides
const SIDE=1.25           # changing lane, m/s
class Seat:
	var m                 # mover
	var s=0.
	var lat=0.            # where it really is
	var off=0.            # the lane line it follows now
	var to=0.             # the lane it wants
	var back=0.           # its place behind the head
	var v=0.
	var row=0
	var lane=0
	var light=false
	var why=[]
var field
var fleet
var line:PackedVector2Array     # a point each metre
var left:PackedFloat32Array     # room to both sides of the line, up to the obstacle
var right:PackedFloat32Array
var bend:PackedFloat32Array     # curvature, positive to the right: the inner lane is shorter by off*bend
var seats:Array=[]
var head=0.
var pace=3.
var boost=1.      # what the road under the file adds
var shape=""                    # lanes now
var stop_at=INF
var rest=0.
var hold=20.
var think=0.
var still=0.
var over=false
var stops=[]                    # named places of the road: [s, point]
var wide=1.
var meeting=false

func _init(f,fl,points:PackedVector2Array,movers:Array):
	field=f
	fleet=fl
	line=points
	var n=line.size()
	left.resize(n)
	right.resize(n)
	bend.resize(n)
	for i in n:
		var d=tangent(i)
		var r=Vector2(-d.y,d.x)
		left[i]=reach(line[i],-r)
		right[i]=reach(line[i],r)
	for i in n:
		var a=maxi(0,i-4)
		var b=mini(n-1,i+4)
		bend[i]=wrapf(tangent(b).angle()-tangent(a).angle(),-PI,PI)/maxf(1.,b-a)
	pace=INF
	for m in movers:
		var q=Seat.new()
		q.m=m
		m.convoy=self
		m.halt()
		m.pinned=false
		q.s=locate(m.p,0.,60.)
		q.lat=lateral(m.p,q.s)
		q.off=q.lat
		q.to=q.lat
		pace=minf(pace,m.top*.9)
		wide=maxf(wide,m.half_w)
		seats.append(q)
	seats.sort_custom(func(a,b): return a.s>b.s)
	head=seats[0].s+1.

func reach(p:Vector2,r:Vector2)->float:
	var a=0.
	while a<9. and field.space(p+r*(a+.25))>.2: a+=.25
	return a
func tangent(i:int)->Vector2: return (line[mini(i+1,line.size()-1)]-line[maxi(i-1,0)]).normalized()
func at(s:float)->Vector2:
	var i=clampi(int(s),0,line.size()-2)
	return line[i].lerp(line[i+1],s-i)
func dir_at(s:float)->Vector2:
	var i=clampi(int(s),0,line.size()-2)
	return tangent(i).lerp(tangent(i+1),clampf(s-i,0.,1.)).normalized()
func locate(p:Vector2,from:float,to:float)->float:
	var best=INF
	var k=0
	for i in range(maxi(0,int(from)),mini(line.size(),int(to)+2)):
		var d=line[i].distance_squared_to(p)
		if d<best:
			best=d
			k=i
	return clampf(k+(p-line[k]).dot(tangent(k)),0.,line.size()-1.)
func lateral(p:Vector2,s:float)->float:
	var d=dir_at(s)
	return (p-at(s)).dot(Vector2(-d.y,d.x))

func drop(m):
	for q in seats:
		if q.m==m:
			m.onward=stops.filter(func(a): return a[0]>q.s+7.).map(func(a): return a[1])
			seats.erase(q)
			break
	m.convoy=null
	m.halt()
	if seats.is_empty(): over=true
func disband():
	for q in seats.duplicate(): drop(q.m)
	over=true

# ---------- several times a second ----------
func decide(dt:float):
	var tail=seats[-1].s
	var l=9.
	var r=9.
	for i in range(maxi(0,int(tail)-3),mini(line.size(),int(head+14.+pace*3.))):
		l=minf(l,left[i])
		r=minf(r,right[i])
	# somebody drives towards us on the same road: both sides keep to their right half in good time
	meeting=false
	for c in fleet.convoys:
		if c==self or c.seats.is_empty(): continue
		for q in [c.seats[0],c.seats[-1]]:
			var p:Vector2=q.m.p
			if p.distance_to(seats[0].m.p)>95. and p.distance_to(seats[-1].m.p)>60.: continue
			var s=locate(p,tail-4.,head+95.)
			if at(s).distance_to(p)<9. and dir_at(s).dot(c.dir_at(q.s))<-.4: meeting=true
	# light rows may take three files, a row with a heavy hull takes two
	var light=files(l,r,minf(wide,1.05),3)
	var heavy=files(l,r,wide,2)
	var name="%d%d%s"%[light.size(),heavy.size()," meeting" if meeting else ""]
	if name!=shape:
		if fleet.talk: print("column at ",snappedf(head,1.),": ",shape," -> ",name,"   ",light,heavy," room ",l," ",r)
		shape=name
		seat(light,heavy)
	else:
		for q in seats:
			var set_of=light if q.light else heavy
			q.to=set_of[mini(q.lane,set_of.size()-1)]

func files(l:float,r:float,w:float,most:int)->Array:
	var out=[]
	if meeting:
		var first=w+.3
		var last=r-w
		var n=clampi(1+int((last-first+.03)/(w*2.+.25)),1,most)
		var step=minf((last-first)/maxf(1.,n-1.),w*2.+.7)
		for i in n: out.append(first+i*step)
		return out
	l=minf(l,7.)
	r=minf(r,7.)
	var span=l+r-2.*(w+.1)
	var n=clampi(1+int(span/(w*2.+AIR)),1,most)
	var step=minf(span/maxf(1.,n-1.),[0.,0.,4.,3.4][n])
	var mid=(r-l)*.5 if l+r<13. else 0.
	for i in n: out.append(mid+(i-(n-1)*.5)*step)
	return out

# Order of the road is kept: the next in line takes the next place, in a row everybody keeps his side.
func seat(light:Array,heavy:Array):
	seats.sort_custom(func(a,b): return a.s>b.s)
	var back=0.
	var i=0
	var number=0
	while i<seats.size():
		var row=seats.slice(i,i+light.size())
		var thin=row.all(func(q): return q.m.half_w<1.05)
		var lanes=light
		if not thin:
			lanes=heavy
			row=seats.slice(i,i+heavy.size())
		i+=row.size()
		row.sort_custom(func(a,b): return a.off<b.off)
		var long=0.
		for q in row: long=maxf(long,q.m.half_l)
		# a short row takes the lanes nearest to where it already is
		var pick=range(row.size())
		if row.size()<lanes.size():
			var best=INF
			for shift in lanes.size()-row.size()+1:
				var cost=0.
				for j in row.size(): cost+=absf(row[j].off-lanes[j+shift])
				if cost<best:
					best=cost
					pick=range(shift,shift+row.size())
		if number>0: back+=long+GAP+.5
		for j in row.size():
			row[j].back=back
			row[j].lane=pick[j]
			row[j].light=thin
			row[j].to=lanes[pick[j]]
			row[j].row=number
		number+=1
		back+=long

# ---------- every step ----------
func step(dt:float):
	if seats.is_empty():
		over=true
		return
	think-=dt
	if think<=0.:
		think=LOOK
		decide(dt)
	var lag=INF
	for q in seats:
		q.s=locate(q.m.p,q.s-3.,q.s+5.)
		q.lat=lateral(q.m.p,q.s)
		lag=minf(lag,q.s+q.back)
	# the head waits for those who fall behind
	if rest>0.:
		rest-=dt
		if rest<=0.: stop_at=INF
	# a file on a road goes as much faster as the road lets it (rts/water.gd); slow ground is left to each machine
	var sum=0.
	for q in seats: sum+=q.m.wade
	boost=maxf(1.,sum/seats.size())
	var goal=minf(head+pace*boost*dt,lag+3.5)
	if goal>stop_at:
		goal=stop_at
		if rest<=0. and lag>stop_at-2.5: rest=hold
	still=0. if rest>0. or seats.any(func(q): return q.v>.4) else still+dt
	head=maxf(head,goal)
	# after a change of order the front crawls on while the tail closes up: a stopped file cannot change lanes
	if rest<=0.:
		for q in seats: head=maxf(head,q.s+q.back-7.)
	# at the end of the road everybody is let go as he comes there
	for q in seats.duplicate():
		if q.s>line.size()-6.: drop(q.m)
	if seats.is_empty(): return
	if still>9.:
		if fleet.talk: print("end of column head ",head," lag ",lag," line ",line.size()," still ",still," seats ",seats.map(func(q): return [q.m.p.snappedf(.1),snappedf(q.s,.1),snappedf(q.back,.1),snappedf(q.off,.1),snappedf(q.to,.1),snappedf(q.v,.1),q.why]))
		disband()
		return
	for q in seats: steer(q,dt)

func steer(q:Seat,dt:float):
	var m=q.m
	var slot=head-q.back
	var top:float=m.top*m.tank.mobility()*m.wade
	var fast=pace*boost
	var v=clampf(fast+(slot-q.s)*.8,fast*.4,minf(top,fast*1.45+.6))
	if rest>0.: v=clampf((slot-q.s)*1.2,0.,minf(top,fast))
	# change lane only into a free one
	var want=move_toward(q.off,q.to,SIDE*dt*clampf(q.v/2.5,0.,1.))
	if want!=q.off:
		for u in seats:
			if u==q or absf(u.s-q.s)>m.half_l+u.m.half_l+GAP*.7: continue
			var need=m.half_w+u.m.half_w+AIR*.6
			var other=u.off if absf(u.off-want)<absf(u.lat-want) else u.lat
			if absf(want-other)<need and absf(want-other)<absf(q.off-other):
				want=q.off
				break
		q.off=want
	# follow whoever is ahead in the same lane
	for u in seats:
		if u==q: continue
		var ds=u.s-q.s
		if ds<=0. or ds>16.: continue
		var side=minf(absf(u.lat-q.lat),absf(u.off-q.off))
		if side>m.half_w+u.m.half_w+AIR*.5: continue
		var k=bend[clampi(int(q.s+ds*.5),0,bend.size()-1)]
		var gap=minf(ds*clampf(1.-q.lat*k,.35,1.),m.p.distance_to(u.m.p)+.15)-m.half_l-u.m.half_l
		v=minf(v,maxf(0.,u.v+(gap-GAP)*1.3))
	var look=3.6+q.v*.55
	var ahead=q.s+look
	var d=dir_at(ahead)
	# the edge of the road ahead has the last word
	var i=clampi(int(ahead),0,line.size()-1)
	var lane=clampf(q.off,minf(0.,-left[i]+m.half_w+.2),maxf(0.,right[i]-m.half_w-.2))
	var aim=at(ahead)+Vector2(-d.y,d.x)*lane
	var to=(aim-m.p).normalized()
	# strangers: predicted for two seconds
	for u in m.near:
		if u.convoy==self: continue
		var rel=u.p-m.p
		var ahead_by=rel.dot(to)
		if ahead_by<.5: continue
		var across=Vector2(-to.y,to.x)
		var t=clampf((ahead_by-m.half_l-u.half_l)/maxf(.5,q.v-u.v.dot(to)),0.,2.)
		var reach=m.half_w+lerpf(u.half_l,u.half_w,absf(u.dir.dot(to)))+.15
		var now=absf(rel.dot(across))
		var then=absf(rel.dot(across)+u.v.dot(across)*t)
		# two columns in their own halves pass side by side and do not brake for each other
		if u.convoy and now>m.half_w+u.half_w+.1 and u.dir.dot(to)<-.8: continue
		if minf(now,then)>reach: continue
		var gap=ahead_by-m.half_l-lerpf(u.half_w,u.half_l,absf(u.dir.dot(to)))
		v=minf(v,maxf(0.,maxf(0.,u.v.dot(to))+(gap-1.5)*.9))
		q.why=[u.p.snappedf(.1),snappedf(now,.01),snappedf(gap,.1),u.convoy!=null]
	var turn=absf(wrapf(to.angle()-m.dir.angle(),-PI,PI))
	if turn>.5: v=minf(v,maxf(1.2,top*(1.1-turn)))
	q.v=move_toward(q.v,v,dt*(5. if v<q.v else 2.6))
	m.wish=to
	m.cap=q.v/m.wade
	m.back=false
	m.arrived=false
	m.wait=still if q==seats[0] or q.row==0 else 0.
