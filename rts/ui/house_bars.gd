extends RefCounted
# The plates over the houses (brief 474): what is being made, one thin bar, the seconds, "+3" for those who wait; a small dim
# sign over a house without work. Drawn on the canvas of marks.gd, under the bars of strength, so a tank is never covered.
# A plate stands behind the roof, over its far corner: neither the house nor its strength lies under it.
const Look=preload("res://rts/ui/skin.gd")
const Forms=preload("res://rts/ui/forms.gd")
const Work=preload("res://rts/house_work.gd")
const WIDE=104.                      # of a plate, in units of a screen 1080 high
const TALL=30.
const FACE=40.                       # the room of the picture
const DOT=22.                        # the sign of the idle
const GAP=3.
static var mode:="all"               # "all" or "picked", the settings (options.gd, house_bars)
static var zoom:=1.                  # the scale of the interface, the settings
var sim
var selection
var cam
var portrait:Callable                # the picture of a tank, hull and gun together (podium.gd); none: the hull alone
var canvas:Control
var k:=1.
var plates:=[]                       # [rect, work, unit] of the last frame, for the checks

func _init(sim_,selection_,cam_):
	sim=sim_
	selection=selection_
	cam=cam_

func shows(u,hover)->bool: return mode=="all" or u==hover or u in selection.picked

func draw(on:Control,hover):
	canvas=on
	plates.clear()
	var screen:=canvas.size
	# a little smaller from afar, never below what can be read
	k=screen.y/1080.*zoom*clampf(remap(cam.size,20.,62.,1.06,.88),.88,1.06)
	for u in sim.units.values():
		if u.m!=null or not u.alive or not u.body.visible or not sim.on_screen(u.at): continue
		if not shows(u,hover) or not sim.seen(selection.team,u): continue
		var q:=Work.of(sim,u,selection.team)
		if q.is_empty(): continue
		var size:=measure(q)
		var at:=top_of(u)-Vector2(size.x*.5,size.y)
		var r:=Rect2(at,size)
		var body:Vector2=cam.project(u.body.global_position)
		if not Rect2(Vector2.ZERO,screen).grow(size.x*.5).has_point(Vector2(at.x+size.x*.5,body.y)): continue
		# close to the edge the plate stays on the screen as long as the house does
		r.position.y=maxf(r.position.y,6.*k)
		plates.append([r,q,u])
	spread()
	for p in plates: plate(Rect2(p[0].position.round(),p[0].size),p[1],p[2])

# The point a plate stands on: over the far corner of the walls, or over the highest thing on the roof when that is higher still.
func top_of(u)->Vector2:
	var foot:Vector3=u.body.global_position
	var high:float=u.tall+.6
	if "crown" in u.body: high=maxf(high,u.body.crown)
	if "low" in u.body and u.body.low>0.: high=u.body.low
	if u.progress<1.: high=u.tall+2.6           # over the cage of a site (marks.gd)
	var top:Vector2=cam.project(foot+Vector3.UP*high)
	top.y-=13.*k                                # its own bar of strength is there
	var wall:float=minf(high,u.tall)*(1. if u.progress<1. else .8)
	for c in [Vector3(-1,0,-1),Vector3(1,0,-1),Vector3(-1,0,1),Vector3(1,0,1)]: top.y=minf(top.y,cam.project(foot+c*u.half*.86+Vector3.UP*wall).y-GAP*k)
	return top

func measure(q:Dictionary)->Vector2:
	if q.what=="idle": return Vector2(DOT,DOT)*k
	var w:=WIDE+(22. if q.more>0 else 0.)
	if q.left<0.: w=78.
	return Vector2(roundf(w*k),roundf(TALL*k))

# Plates that would lie on one another move apart upwards, the nearer house keeps its place.
func spread():
	plates.sort_custom(func(a,b): return a[0].end.y>b[0].end.y)
	for i in plates.size():
		for turn in 4:
			var free:=true
			for n in i:
				if plates[i][0].grow(GAP*k*.5).intersects(plates[n][0]):
					plates[i][0].position.y=plates[n][0].position.y-plates[i][0].size.y-GAP*k
					free=false
			if free: break

# ---------- the drawing ----------
func plate(r:Rect2,q:Dictionary,u):
	var item:=canvas.get_canvas_item()
	if q.what=="idle":
		idle(r,item)
		return
	var own:bool=u.team==selection.team
	var ink:Color=Look.coat(u.team)
	var stands:bool=q.stop in ["energy","builder"]
	var hue:Color=Look.ENERGY if stands or q.what in ["site","refit"] else ink
	glass(r,item,.34,Look.ENERGY if stands else Color(.93,.99,1.))
	if not own: Forms.rim(item,r,radius(r),Color(ink,.8),Color(ink,.45),maxf(1.,1.4*k))
	# what it is
	var box:=Rect2(r.position+Vector2(4,3)*k,Vector2(FACE-6.,TALL-6.)*k)
	face(box,q,.55 if stands else 1.)
	# how long and how many
	var x:=r.position.x+FACE*k
	var to:=r.end.x-9.*k
	var y:=r.position.y+11.*k
	if q.left>=0.:
		var words:String={"builder":"стоит","coming":"едет"}.get(q.stop,Work.clock(q.left))
		var from:=x
		if q.stop=="energy":
			var bolt:=Look.art("energy",maxi(1,roundi(15.*k)))
			canvas.draw_texture(bolt,(Vector2(x+6.*k,y)-bolt.get_size()*.5).round())
			from+=15.*k
		say(words,from,y,14.,Look.ENERGY if stands else (Look.DIM if q.stop=="coming" else Look.TXT),800)
		if q.more>0: say("+%d"%q.more,to,y,13.,Look.DIM,700,1.)
	var line:=Rect2(Vector2(x,roundf(r.position.y+(20.5 if q.left>=0. else 12.5)*k)),Vector2(to-x,roundf(5.*k)))
	bar(line,item,q.done,hue,stands or q.stop=="coming")

func radius(r:Rect2)->float: return minf(11.*k,r.size.y*.5)
func glass(r:Rect2,item:RID,rim:float,tint:Color):
	Forms.halo(item,Rect2(r.position+Vector2(0,1.5*k),r.size),radius(r),Color(0,.02,.03,.34),7.*k)
	Forms.sheet(item,r,radius(r),Color(.09,.14,.17,.80),Color(.03,.06,.08,.86))
	Forms.rim(item,r,radius(r),Color(tint,rim+.1),Color(tint,rim*.35),maxf(1.,1.2*k))

func bar(r:Rect2,item:RID,part:float,c:Color,still:bool):
	var turn:=r.size.y*.5
	Forms.sheet(item,r,turn,Color(0,.01,.02,.70),Color(.10,.15,.17,.70))
	if part<=0.: return
	var on:=Rect2(r.position,Vector2(maxf(r.size.y,r.size.x*part),r.size.y))
	if still: c=c.darkened(.28)
	else: Forms.halo(item,on,turn,Color(c,.30),3.5*k)
	Forms.sheet(item,on,turn,c.lightened(.36),c.darkened(.04))

func face(box:Rect2,q:Dictionary,bright:float):
	var tone:=Color(bright,bright,bright,1.)
	if q.what=="tank" and portrait.is_valid():
		var t=portrait.call(q.face[0].trim_prefix("hull_"),q.face[1].trim_prefix("gun_"),0,0,Look.me)
		if t:
			var size:Vector2=t.get_size()*minf(box.size.x/t.get_width(),box.size.y/t.get_height())*1.22
			canvas.draw_texture_rect(t,Rect2((box.get_center()-size*.5).round(),size),false,tone)
			return
	var from=Look.picture(q.face[0],Look.me)
	if from==null:
		var sign_:=Look.drawn(q.face[0],maxi(1,roundi(25.*k)))
		if sign_: canvas.draw_texture(sign_,(box.get_center()-sign_.get_size()*.5).round(),tone)
		return
	var s:float=minf(box.size.x/from.size.x,box.size.y/from.size.y)
	canvas.draw_texture_rect_region(Look.atlas,Rect2((box.get_center()-from.size*s*.5).round(),from.size*s),from,tone)

func idle(r:Rect2,item:RID):
	Forms.sheet(item,r,r.size.y*.5,Color(.09,.14,.17,.50),Color(.03,.06,.08,.56))
	Forms.rim(item,r,r.size.y*.5,Color(.93,.99,1.,.26),Color(.93,.99,1.,.10),maxf(1.,1.1*k))
	var c:=r.get_center()
	# two short strokes, the sign of a pause
	for side in [-1.,1.]: Forms.sheet(item,Rect2(c+Vector2(side*3.1-1.3,-4.5)*k,Vector2(2.6,9.)*k),1.3*k,Color(Look.DIM,.72),Color(Look.DIM,.60))

func say(s:String,x:float,y:float,size:float,c:Color,weight:int,side:=0.):
	var f:=Look.font(weight)
	var p:=maxi(Look.MIN_PX,roundi(size*k))
	var wide:=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,p).x
	var at:=Vector2(roundf(x-wide*side),roundf(y+p*.36))
	canvas.draw_string(f,at+Vector2(0,maxf(1.,k)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,p,Color(0,.02,.03,.6))
	canvas.draw_string(f,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,p,c)
