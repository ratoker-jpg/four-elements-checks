extends RefCounted
# "Что нового": a large window over the hangar. The list of releases on the left, the cards of the chosen one on the right
# (news_cards.gd), a picture over the whole screen (news_zoom.gd). What it tells lies in news/.
const Look=preload("res://rts/ui/skin.gd")
const News=preload("res://rts/ui/news.gd")
const Cards=preload("res://rts/ui/news_cards.gd")
const Zoom=preload("res://rts/ui/news_zoom.gd")
const RAIL=338.
const HEAD=100.
const EDGE=26.

static func box(p)->Rect2:
	var w=minf(1720.,p.units.x-100.)
	var h=minf(1180.,p.units.y-90.)
	return Rect2((p.units.x-w)*.5,(p.units.y-h)*.5,w,h)

# The page comes or goes: called on every change of the page.
static func turn(p,on:bool):
	if not on:
		if p.news:
			p.news.visible=false
			p.news.zoom.close()
			News.forget()                # the pictures weigh some forty megabytes while the window is open
		return
	if p.news==null:
		p.news=Cards.new()
		p.news.hud=p
		p.add_child(p.news)
		p.news.zoom=Zoom.new()
		p.news.zoom.hud=p
		p.news.zoom.visible=false
		p.add_child(p.news.zoom)
	var f=p.shell.profile
	p.news.list=News.releases()
	p.news.laid_for=[]
	p.news.fresh=News.unseen(p.news.list,f.news)
	p.news.begin()
	if p.news.fresh:
		f.news=p.news.list[0].id
		f.save()

static func draw(p):
	var r=box(p)
	var n=p.news
	p.rect(Rect2(Vector2.ZERO,p.units),Color(.01,.02,.025,.35))
	p.slab(r,26.,Look.own(),.45,.25)
	var x=r.position.x+EDGE+4
	p.say("Что нового",x,r.position.y+HEAD*.5+2,38,Look.TXT,800)
	var close=Rect2(r.end.x-EDGE-50,r.position.y+25,50,50)
	var c=p.button_face(close,p.CARD,"news:close",false,false)
	p.icon("cancel",c.get_center(),22)
	p.zone(close,"news:close","","",func(_e): p.act("back"))
	if n==null or n.list.is_empty():
		p.say("Пока рассказать нечего",r.get_center().x,r.get_center().y,24,Look.DIM,600,.5)
		return
	var now=n.list[n.chosen]
	var left=r.position.x+EDGE+RAIL
	var room=Rect2(left,r.position.y+HEAD,r.end.x-EDGE+8-left,r.size.y-HEAD-EDGE)
	n.set_room(room)
	if n.zoom.visible and n.zoom.size!=p.size: n.zoom.fit()
	var w=p.width(now.date,18,600)+26
	p.say(now.title,left+4,r.position.y+HEAD*.5+2,28,Look.TXT,800,0.,close.position.x-left-w-40)
	rail(p,n,Rect2(r.position.x+EDGE-8,r.position.y+HEAD,RAIL-18,room.size.y))

static func rail(p,n,r:Rect2):
	var y=r.position.y
	for i in n.list.size():
		var q=n.list[i]
		var lines=n.lines_of(q.title,r.size.x-32,19,700)
		var h=52.+lines.size()*25.
		if y+h>r.end.y: break
		var b=Rect2(r.position.x,y,r.size.x,h)
		var on:bool=i==n.chosen
		b=p.button_face(b,p.CARD,"release:%d"%i,on,false,Color.TRANSPARENT,.75)
		p.say(q.date+(" · сборка %d"%q.build if q.get("build",0)>0 else ""),b.position.x+16,b.position.y+23,16,Look.label(),700)
		if q.id in n.fresh: badge(p,Vector2(b.end.x-14,b.position.y+23),14.,1.)
		for j in lines.size(): p.say(lines[j],b.position.x+16,b.position.y+49+j*25,19,Look.TXT,700)
		p.zone(Rect2(r.position.x,y,r.size.x,h),"release:%d"%i,"","",func(_e): n.choose(i))
		y+=h+10
		if not on: continue
		# the cards of the chosen one by name: a press brings the card up
		var reading=n.reading()
		for j in q.cards.size():
			var row=Rect2(r.position.x+4,y,r.size.x-8,40)
			if row.end.y>r.end.y: break
			var id="card:%d"%j
			var lit=p.soft(id+"at",1. if j==reading else 0.,.2)
			var over=p.soft(id+"over",1. if p.hot==id else 0.,.14)
			if lit+over>0.: p.sheet(row,p.KEY,Color(.90,.97,1.,.10*lit+.08*over),Color(.90,.97,1.,.06*lit+.05*over))
			p.say(q.cards[j].title,row.position.x+14,row.get_center().y,17,Look.DIM.lerp(Look.TXT,maxf(lit,over)),500+100*int(j==reading),0.,row.size.x-24)
			p.zone(row,id,"","",func(_e):
				n.last_lit=j
				n.reach(j))
			y+=42
		y+=12
	var tips=["Щелчок по снимку: на весь экран.","Белую шторку тяни мышью."]
	var foot=[]
	for s in tips: foot.append_array(n.lines_of(s,r.size.x-28,16))
	var top=r.end.y-foot.size()*23.
	if top>y+10: for i in foot.size(): p.say(foot[i],r.position.x+18,top+i*23+8,16,Color(Look.DIM,.85),500)

# The mark of what has not been opened yet: amber, as everything that asks to be looked at. side 1: ends at the place.
static func badge(p,at:Vector2,size_:float,side:=0.):
	var w=p.width("новое",size_,800)+size_*1.3
	var r=Rect2(at.x-w*side,at.y-size_*.85,w,size_*1.7)
	p.halo(r,r.size.y*.5,Color(Look.ENERGY,.40),8.)
	p.sheet(r,r.size.y*.5,Look.ENERGY.lightened(.25),Look.ENERGY)
	p.say("новое",r.get_center().x,r.get_center().y-size_*.04,size_,Color("2a1c02"),800,.5)
# The keys of the page: true when the key did something here.
static func key(p,code:int)->bool:
	var n=p.news
	if n==null: return false
	if n.zoom.visible:
		match code:
			KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER,KEY_SPACE: n.zoom.close()
			KEY_LEFT,KEY_UP: n.zoom.turn(-1)
			KEY_RIGHT,KEY_DOWN: n.zoom.turn(1)
		return true
	match code:
		KEY_DOWN: n.roll(150.)
		KEY_UP: n.roll(-150.)
		KEY_PAGEDOWN,KEY_SPACE: n.roll(n.units.y*.9)
		KEY_PAGEUP: n.roll(-n.units.y*.9)
		KEY_HOME: n.roll_to(0.)
		KEY_END: n.roll_to(n.most())
		_: return false
	return true

static func waiting(shell)->bool: return not News.unseen(book(shell),shell.profile.news).is_empty()
# Read once for the mark in the menu, which asks every frame.
static func book(shell)->Array:
	if not shell.has_meta("news"): shell.set_meta("news",News.releases())
	return shell.get_meta("news")
