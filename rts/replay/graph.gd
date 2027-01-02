extends "res://rts/ui/pane.gd"
# The chart over the line of time of a replay (brief 424): an army, an income or the losses of every side, the fights behind
# them, what happened on the lines, and along the bottom the colour of whoever was ahead. Drawn anew only when something of
# it changed; the mouse and the moving line are the viewer's.
const METRICS={"army":"Армия","income":"Доход","lost":"Потери"}
const FIGHT=Color(.93,.97,1.)      # no colour of its own: a side may be yellow, orange, anything
const LEAD=6.                 # height of the strip of the leader
# how the line of each side is drawn, so that they are told apart without colour: [dash, gap], none for a whole line
const DASHES=[[],[11.,6.],[3.,5.],[18.,5.,3.,5.]]
var story
var film
var inks:=[]
var edges:=[]                 # what a line lies on: dark, or the own deep colour of a side whose line had to be made lighter
var metric:="army"
var last:=0                   # the last second shown
var left:=84.                 # where the line of time begins and ends, inside this plate
var right:=84.
var said=null

func k()->float: return hud.k()
func show_it(key:Array):
	if key==said: return
	said=key
	queue_redraw()
func _has_point(_p:Vector2)->bool: return false
func books()->Array: return {"army":story.army,"income":story.income,"lost":story.lost}[metric]
func x_of(ms:float)->float: return left+(units.x-left-right)*ms/maxf(1.,film.length)
func floor_()->float: return units.y-LEAD-5.

# The next round number: 120 -> 150, 830 -> 1000. The scale stays while the lines grow under it.
static func round_up(v:float)->float:
	var k:=pow(10.,floorf(log(maxf(v,1.))/log(10.)))
	for m in [1.,1.5,2.,3.,4.,5.,6.,8.,10.]: if v<=m*k: return m*k
	return 10.*k
func y_of(v:float,top:float)->float: return floor_()-(floor_()-8.)*clampf(v/top,0.,1.)

func paint():
	if story==null: return
	var list:=books()
	var most:=100.
	for row in list: for s in last+1: if row[s]>most: most=row[s]
	var top:=round_up(most)
	var a:=x_of(0)
	var b:=x_of(film.length)
	sheet(Rect2(a,4.,b-a,floor_()-4.),4.,Color(0,.02,.03,.34))
	for q in story.fights:
		if q.from>last*1000: break
		var x:=x_of(q.from)
		var w:=maxf(2.5,x_of(minf(q.to,last*1000.))-x)
		rect(Rect2(x,4.,w,floor_()-4.),Color(FIGHT,.15))
		rect(Rect2(x,4.,w,3.),Color(FIGHT,.8))
	for part in [.5,1.]:
		var y:=y_of(top*part,top)
		line(Vector2(a,y),Vector2(b,y),Color(1,1,1,.13))
		say(preload("res://rts/ui/score.gd").amount(top*part),a-8.,y+(4. if part==1. else 0.),13,Look.DIM,600,1.)
	say("0",a-8.,floor_()-3.,13,Look.DIM,600,1.)
	# no more points than there are pixels
	var stride:=maxi(1,int(story.count/maxf(1.,(b-a)*k())))
	for n in range(list.size()-1,-1,-1):
		var row:PackedFloat32Array=list[n]
		var points:=PackedVector2Array()
		var s:=0
		while s<=last:
			if row[s]>=0.: points.append(Vector2(x_of(s*1000.),y_of(row[s],top))*k())
			s+=stride
		if row[last]>=0.: points.append(Vector2(x_of(minf(last*1000.,film.length)),y_of(row[last],top))*k())
		stroke(points,inks[n],edges[n],DASHES[n%4],2.4)
		if points: draw_circle(points[-1],4.*k(),inks[n],true,-1.,true)
	happened(list,top)
	strip(a,stride)

func stroke(points:PackedVector2Array,c:Color,under_:Color,dash:Array,w:float):
	if points.size()<2: return
	var wide:=maxf(1.5,w*k())
	draw_polyline(points,under_,wide+2.,true)
	if dash.is_empty():
		draw_polyline(points,c,wide,true)
		return
	var out:=PackedVector2Array()
	var turn:=0
	var room:float=dash[0]*k()
	for i in range(1,points.size()):
		var p:=points[i-1]
		var far:=p.distance_to(points[i])
		if far<=0.: continue
		var way:=(points[i]-p)/far
		while far>0.:
			var go:=minf(far,room)
			if turn%2==0: out.append_array([p,p+way*go])
			p+=way*go
			far-=go
			room-=go
			if room<=.001:
				turn=(turn+1)%dash.size()
				room=dash[turn]*k()
	if out.size()>1: draw_multiline(out,c,wide,true)

# A new level of a headquarters is a disc with its number, a house lost a cross, a headquarters lost a large one.
func happened(list:Array,top:float):
	var taken:={}                    # the houses of one blow make one cross
	for m in film.marks:
		if m[0]>last*1000: continue
		if not m[1] in ["tier","raze","hq"]: continue
		var x:=x_of(m[0])
		var v:float=list[m[2]][story.slot(m[0])]
		var at:=Vector2(x,clampf(y_of(maxf(0.,v),top),14.,floor_()-9.))
		var ink:Color=inks[m[2]]
		if m[1]=="tier":
			draw_circle(at*k(),9.5*k(),Color(0,.03,.04,.95),true,-1.,true)
			draw_circle(at*k(),8.*k(),ink,true,-1.,true)
			say(str(m[3]).right(1),at.x,at.y,13,Color(0,.05,.07),800,.5)
			continue
		var key:="%d %d"%[m[2],roundi(x/9.)]
		if m[1]=="raze" and taken.has(key): continue
		taken[key]=true
		var r:=4.5 if m[1]=="raze" else 8.
		for c in [[Color(0,.03,.04,.9),5.5],[ink.lerp(Color.WHITE,.25),2.6]]:
			for d in [Vector2(r,r),Vector2(r,-r)]: draw_line((at-d)*k(),(at+d)*k(),c[0],c[1]*k(),true)

# Who was ahead: the colour of that side; dark while the armies were even. The sides of a pair also lie at different heights.
func strip(a:float,stride:int):
	var y:float=units.y-LEAD
	rect(Rect2(a,y,x_of(film.length)-a,LEAD),Color(0,.02,.03,.5))
	var s:=0
	while s<=last:
		var who:int=-1 if story.even[s] else story.leader[s]
		var from:=s
		while s<=last and (-1 if story.even[s] else story.leader[s])==who: s+=stride
		if who<0: continue
		var x:=x_of(from*1000.)
		var half:bool=inks.size()==2
		rect(Rect2(x,y+(LEAD*.5 if half and who==1 else 0.),maxf(1.,x_of(minf(s*1000.,film.length))-x),LEAD*.5 if half else LEAD),inks[who])
