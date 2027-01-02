extends RefCounted
# The setup page: seats on the left, the map on the right. p is the page (screens.gd), the data is shell.lobby.
const Look=preload("res://rts/ui/skin.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Traits=preload("res://rts/traits.gd")
const TOP=352.
const STEP=112.
const WIDE=1130.
const WARNS={"medium":"Средний нападает рано: первые танки к третьей минуте","easy":"Лёгкий первые семь минут большим отрядом не ходит"}

static func left(p)->float: return 130.+p.left()
static func map_at(p)->Vector2: return Vector2(1312+p.left(),232)

static func draw(p):
	p.backdrop(.2)
	var x=left(p)
	var l=p.shell.lobby
	p.say("Новая партия",x-3,144,52,Look.TXT,800)
	var now=l.preset_now()
	var at=x
	for q in Lobby.PRESETS:
		var w=p.width(q[1],17,700)+44
		p.option(Rect2(at,226,w,48),"preset:"+q[0],q[1],q[0]==now,17)
		at+=w+8
	# which rules the match is played by (rts/rules_mode.gd), kept with the settings
	var rules:String=p.shell.options.rules
	p.say("Правила",x+540,250,13,Look.DIM,600)
	p.option(Rect2(x+616,226,150,48),"rules:usual","Обычные",rules=="usual",17)
	p.option(Rect2(x+774,226,174,48),"rules:c","Проба C",rules=="c",17)
	p.option(Rect2(x+956,226,174,48),"rules:s","Проба S",rules=="s",17)
	if rules=="c": p.say("Старшие танки стоят минералы и элементы, модификации покупаются",x+616,296,14,Look.ENERGY,600)
	if rules=="s": p.say("T2 и T3 изучает лаборатория, без опыта. Карты с базами: «Плато» и «Дуэль»",x+616,296,14,Look.ENERGY,600)
	for q in [[96,"Игрок"],[282,"Кто играет"],[744,"Фракция"],[972,"Команда"]]: p.say(q[1],x+q[0],328,13,Look.DIM,600)
	for i in 4: seat(p,i,Rect2(x,TOP+i*STEP,WIDE,STEP-12))
	var why=l.reason()
	var y=TOP+4*STEP+36
	# what the levels are like, in one honest line under their buttons
	var levels=l.playing().slice(1).map(func(q): return q.who)
	var told=WARNS.get("medium" if "medium" in levels else ("easy" if "easy" in levels else ""),"")
	if told: p.say(told,x+282,TOP+4*STEP+8,15,Look.DIM,600,0.,456)
	p.button(Rect2(x,y,300,62),"start","Начать",22,why!="")
	p.link(x+344,y+31,"back","Назад")
	if why:
		p.icon("alert",Vector2(x+12,y+88),22,Look.ENERGY)
		p.say(why,x+34,y+88,17,Look.ENERGY,600)
	# in line with the button, at the right end of the seats
	var x2=x+WIDE-3*128.
	p.say("Время суток",x2,y-14,13,Look.DIM,600)
	for i in 3: p.option(Rect2(x2+i*128,y+4,124,44),"hours:"+Lobby.HOURS[i][0],Lobby.HOURS[i][1],l.hours==Lobby.HOURS[i][0],16)
	place(p,l)

static func seat(p,i:int,r:Rect2):
	var s=p.shell.lobby.seats[i]
	var shut:bool=s.who=="closed"
	var c:Color=Look.COATS[s.faction]
	var y=r.get_center().y
	var x=r.position.x
	p.slab(r,p.PLATE,c if not shut else Color("8fa3ab"),.55 if shut else 0.,0. if shut else .35)
	if shut:
		p.icon("person",Vector2(x+50,y),30,Look.OFF)
		p.say("Место свободно",x+96,y,18,Look.DIM,600)
	else:
		p.art("element_"+s.faction,Vector2(x+52,y),58)
		p.say("Ты" if i==0 else "Бот",x+96,y-13,23,Look.TXT,700)
		p.say(Look.TITLES[s.faction],x+96,y+16,15,c.lerp(Color.WHITE,.35),700)
		p.say(Traits.about(s.faction).get("plus",""),x+96,y+37,13,Look.DIM,500,0.,r.size.x-112.)
	if i==0: p.say("Управляешь сам",x+282,y,17,Look.DIM)
	else:
		for n in 4:
			var q=Lobby.WHO[n]
			if Lobby.soon(q[0]):
				later(p,Rect2(x+282+n*110,y-22,106,44),q[1])
				continue
			p.option(Rect2(x+282+n*110,y-22,106,44),"who:%d:%s"%[i,q[0]],q[1],s.who==q[0],16,shut)
	if shut: return
	for n in 4:
		var f=Look.FACTIONS[n]
		var b=Rect2(x+744+n*52,y-22,48,44)
		var id="faction:%d:%s"%[i,f]
		var on:bool=s.faction==f
		b=p.button_face(b,p.KEY,id,on,false,Look.COATS[f])
		p.art("element_"+f,b.get_center(),30,Color.WHITE if on or p.hot==id else Color(1,1,1,.6))
		p.zone(b,id,Look.TITLES[f],"",func(_e): p.act(id))
	for n in 4: p.option(Rect2(x+972+n*36,y-22,33,44),"team:%d:%d"%[i,n+1],str(n+1),s.team==n+1,17)

# What will come later: no key, only its place.
static func later(p,r:Rect2,text:String):
	p.sheet(r,p.KEY,Color(0,.02,.03,.16))
	p.say(text,r.get_center().x,r.get_center().y-8,15,Look.OFF,700,.5)
	p.say("скоро",r.get_center().x,r.get_center().y+11,12,Look.OFF,600,.5)

# The map from above; the seats wear the colours of those who play.
static func picture(p,l,at:Vector2,side:float,seats=null):
	var m=l.maps[l.map]
	var t=l.preview(l.map)
	if t: p.picture_round(t,Rect2(at,Vector2(side,side)),p.CARD)
	else:
		var ground:Color=p.PageMaps.GROUND.get(m.biome,Color("5a7a35"))
		p.sheet(Rect2(at,Vector2(side,side)),p.CARD,ground,ground.darkened(.3))
	var live=l.playing()
	if seats==null: seats=l.seating() if live.size()<=m.places.size() else []
	for i in seats.size():
		var c:Color=Look.COATS[live[i].faction]
		var q=at+m.places[m.hqs.find(seats[i])]*side
		var dot=Rect2(q-Vector2(17,17),Vector2(34,34))
		p.halo(dot,17,Color(c,.7),14.)
		p.sheet(dot,17,Color(c.darkened(.45),.95))
		p.rim(dot,17,c.lightened(.3),c,2.)
		p.art("element_"+live[i].faction,q,24)

static func place(p,l):
	var m=l.maps[l.map]
	var at=map_at(p)
	var mid=at.x+240
	p.slab(Rect2(at.x-20,at.y-20,520,744),24.,Look.own(),.1,.15)
	picture(p,l,at,480.)
	p.zone(Rect2(at,Vector2(480,480)),"maps","","",func(_e): p.act("maps"))
	if p.hot=="maps": p.rim(Rect2(at,Vector2(480,480)),p.CARD,Color(1,1,1,.8),Color(1,1,1,.4),2.)
	p.say(m.name,mid,at.y+516,30,Look.TXT,800,.5)
	p.say("мест %d  ·  %s"%[m.seats,m.size],mid,at.y+546,14,Look.label(),700,.5,470)
	p.option(Rect2(at.x,at.y+640,480,56),"maps","Другая карта, всего %d"%(l.maps.size()-int(l.maps.any(func(q): return q.id==Lobby.RANDOM))),false,19)
	# what it is about, in two lines
	var lines=[""]
	for w in m.note.split(" "):
		if lines[-1]!="" and p.width(lines[-1]+" "+w,16,500)>470.: lines.append(w)
		else: lines[-1]=(lines[-1]+" "+w).strip_edges()
	for i in lines.size(): p.say(lines[i],mid,at.y+582+i*24,16,Look.DIM,500,.5)
