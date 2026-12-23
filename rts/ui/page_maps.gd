extends RefCounted
# The maps as a sheet of pictures: opened from the setup page, one click takes a map and leads back. p is the page (screens.gd).
const Look=preload("res://rts/ui/skin.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const ACROSS=7
const DOWN=3
const TOP=236.
const TILE=Vector2(227,240)
const STEP=Vector2(239,252)
const PIC=180.
const GROUND={"green":Color("5a7a35"),"sand":Color("a98350"),"snow":Color("93a4b8"),"ash":Color("4d4644")}

static func left(p)->float: return 130.+p.left()
static func leaves(l)->int: return maxi(1,ceili(l.shown().size()/float(ACROSS*DOWN)))

static func draw(p):
	p.backdrop(.2)
	var x=left(p)
	var l=p.shell.lobby
	p.say("Выбери карту",x-3,104,44,Look.TXT,800)
	# how many play, then what kind of land it is
	var at=x+p.say("Игроков",x,184,14,Look.DIM,600)+12
	for q in [[2,"2"],[4,"4"],[0,"Все"]]:
		var w=58. if q[0]==0 else 44.
		p.option(Rect2(at,162,w,44),"seats:%d"%q[0],q[1],l.seats_shown==q[0],17)
		at+=w+6
	at+=26
	at+=p.say("Тип",at,184,14,Look.DIM,600)+12
	for q in [["","Любой"]]+Lobby.KINDS:
		var w=p.width(q[1],16,700)+32
		var some:bool=q[0]=="" or l.maps.any(func(m): return l.fits(m,l.seats_shown,q[0]))
		if some: p.option(Rect2(at,162,w,44),"kind:"+q[0],q[1],l.kind_shown==q[0],16)
		else: p.say(q[1],at+w*.5,184,16,Look.OFF,700,.5)
		at+=w+6
	var list=l.shown()
	var last=leaves(l)
	l.leaf=clampi(l.leaf,0,last-1)
	var from=l.leaf*ACROSS*DOWN
	var told=""
	for n in mini(ACROSS*DOWN,list.size()-from):
		var i:int=list[from+n]
		tile(p,l,i,Rect2(Vector2(x+(n%ACROSS)*STEP.x,TOP+(n/ACROSS)*STEP.y),TILE))
		if p.hot=="take:%d"%i: told=l.maps[i].note
	if l.unread(): p.restless=true
	if list.size()<=1: p.say("Таких карт пока нет",x+STEP.x*3.5,TOP+STEP.y*1.5,20,Look.DIM,600,.5)
	p.link(x,1022,"back","Назад")
	p.say(told if told else l.maps[l.map].note,x+190,1022,17,Look.TXT if told else Look.DIM,600,0.,1100)
	if last>1:
		var end=x+STEP.x*ACROSS-12.
		p.arrow(Rect2(end-190,995,54,54),"leaf:-1","left")
		p.say("%d из %d"%[l.leaf+1,last],end-95,1022,17,Look.TXT,700,.5)
		p.arrow(Rect2(end-54,995,54,54),"leaf:1","right")

static func tile(p,l,i:int,r:Rect2):
	var m=l.maps[i]
	var id="take:%d"%i
	var small:bool=int(m.seats)<l.playing().size()       # not enough places for those who play
	r=p.button_face(r,p.CARD,id,i==l.map,small,Color.TRANSPARENT,.75)
	var pic=Rect2(r.position.x+(r.size.x-PIC)*.5,r.position.y+6,PIC,PIC)
	var t=l.small(i)
	var pale=Color(1,1,1,.35 if small else 1.)
	if t: p.picture_round(t,pic,p.KEY,pale)
	else:
		var c:Color=GROUND.get(m.biome,GROUND.green)
		p.sheet(pic,p.KEY,Color(c,pale.a),Color(c.darkened(.3),pale.a))
		for q in m.places: p.sheet(Rect2(pic.position+q*PIC-Vector2(6,6),Vector2(12,12)),6,Color(1,1,1,.85*pale.a))
	var c=r.get_center().x
	p.say(m.name,c,r.position.y+201,16,Look.OFF if small else Look.TXT,800,.5,r.size.x-12)
	p.say("Мало мест: %d"%int(m.seats) if small else l.line(m),c,r.position.y+222,13,Look.OFF if small else Look.DIM,600,.5,r.size.x-10)
	p.zone(r,id,m.name,"",func(_e): p.act(id) if not small else null,small)
	# how many places it has
	if m.id!=Lobby.RANDOM:
		var b=Rect2(pic.end.x-43,pic.position.y+6,37,22)
		p.sheet(b,8,Color(.03,.06,.08,.78),Color(.03,.06,.08,.78))
		p.icon("person",Vector2(b.position.x+12,b.get_center().y),14,Look.TXT)
		p.say(str(int(m.seats)),b.end.x-9,b.get_center().y,14,Look.TXT,800,.5)
