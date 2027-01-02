extends RefCounted
# The setup page: seats on the left, the map on the right. p is the page (screens.gd), the data is shell.lobby.
const Look=preload("res://rts/ui/skin.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Traits=preload("res://rts/traits.gd")
const Entrants=preload("res://rts/tournament/entrants.gd")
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
	var vs:String=l.rival()
	p.say("Правила",x+540,250,13,Look.DIM,600)
	if vs!="":
		off(p,Rect2(x+616,226,514,48),"Правила турнира: по ним учились Astra и Opus")
		rules=""
	else:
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
	if vs!="": off(p,Rect2(x2,y+4,380,44),"Смена, как в турнире")
	else: for i in 3: p.option(Rect2(x2+i*128,y+4,124,44),"hours:"+Lobby.HOURS[i][0],Lobby.HOURS[i][1],l.hours==Lobby.HOURS[i][0],16)
	place(p,l)

static func seat(p,i:int,r:Rect2):
	var l=p.shell.lobby
	var s=l.seats[i]
	var shut:bool=s.who=="closed"
	var bot:Dictionary=l.entrant() if i==1 else {}      # a participant of the tournament sits here
	var c:Color=colour(l,i,s.faction)
	var y=r.get_center().y
	var x=r.position.x
	p.slab(r,p.PLATE,c if not shut else Color("8fa3ab"),.55 if shut else 0.,0. if shut else .35)
	if shut:
		p.icon("person",Vector2(x+50,y),30,Look.OFF)
		p.say("Место свободно",x+96,y,18,Look.DIM,600)
	elif not bot.is_empty():
		if bot.emblem: p.draw_texture_rect(bot.emblem,p.big(Rect2(x+23,y-29,58,58)),false)
		p.say(bot.name,x+96,y-13,23,Look.TXT,700)
		p.say("версия %d"%bot.version,x+96,y+16,15,c.lerp(Color.WHITE,.35),700)
		p.say("%s играет один на один на «Плато» и видит только своё, как в турнире"%bot.name,x+282,y+36,13,Look.DIM,500,0.,r.size.x-298.)
	else:
		p.art("element_"+s.faction,Vector2(x+52,y),58)
		p.say("Ты" if i==0 else "Бот",x+96,y-13,23,Look.TXT,700)
		p.say(Look.TITLES[s.faction],x+96,y+16,15,c.lerp(Color.WHITE,.35),700)
		# the rules of the tournament have no traits of the factions; with no Python the line says why the bots are pale
		var told:String=Traits.about(s.faction).get("plus","")
		if l.rival()!="": told="особенности фракций в правилах турнира выключены"
		if i==1 and not l.bots().is_empty() and Entrants.python()=="": p.say("Для %s нужен Python 3.9 или новее, на компьютере он не найден"%" и ".join(PackedStringArray(names(l))),x+282,y+36,13,Look.ENERGY,600,0.,r.size.x-298.)
		else: p.say(told,x+96,y+37,13,Look.DIM,500,0.,r.size.x-112.)
	if i==0: p.say("Управляешь сам",x+282,y,17,Look.DIM)
	elif i==1 and not l.bots().is_empty(): rivals(p,l,x,y,s)
	else:
		for n in 4:
			var q=Lobby.WHO[n]
			if Lobby.soon(q[0]):
				later(p,Rect2(x+282+n*110,y-22,106,44),q[1])
				continue
			p.option(Rect2(x+282+n*110,y-22,106,44),"who:%d:%s"%[i,q[0]],q[1],s.who==q[0],16,shut)
	if shut: return
	if not bot.is_empty(): p.say("цвет и герб свои",x+744,y,15,Look.DIM,600)
	else: for n in 4:
		var f=Look.FACTIONS[n]
		var b=Rect2(x+744+n*52,y-22,48,44)
		var id="faction:%d:%s"%[i,f]
		var on:bool=s.faction==f
		b=p.button_face(b,p.KEY,id,on,false,Look.COATS[f])
		p.art("element_"+f,b.get_center(),30,Color.WHITE if on or p.hot==id else Color(1,1,1,.6))
		p.zone(b,id,Look.TITLES[f],"",func(_e): p.act(id))
	for n in 4: p.option(Rect2(x+972+n*36,y-22,33,44),"team:%d:%d"%[i,n+1],str(n+1),s.team==n+1,17)

static func names(l)->Array: return l.bots().slice(0,2).map(func(q): return q.name)
# The colour a seat wears: a participant has his own.
static func colour(l,i:int,faction:String)->Color:
	if i==1 and l.rival()!="": return Color.from_string(str(l.entrant().get("color","")),Look.COATS[faction])
	return Look.COATS[faction]
# Who the first rival is: our levels, the participants of the tournament, nobody. One row, each key as wide as its word.
static func rivals(p,l,x:float,y:float,s):
	var python:bool=Entrants.python()!=""
	var keys=[]          # [id, word, chosen, may be chosen]
	for q in Lobby.WHO.slice(0,3): keys.append(["who:1:"+q[0],q[1],l.rival()=="" and s.who==q[0],not Lobby.soon(q[0])])
	for n in names(l): keys.append(["rival:"+n,n,l.rival()==n,python])
	keys.append(["who:1:closed","Закрыто",s.who=="closed",true])
	var words:=0.
	for q in keys: words+=p.width(q[1],15,700)
	var pad:float=(450.-words-4.*(keys.size()-1))/keys.size()
	var at:float=x+282
	for q in keys:
		var r=Rect2(at,y-22,p.width(q[1],15,700)+pad,44)
		if q[3]: p.option(r,q[0],q[1],q[2],15,s.who=="closed")
		else: off(p,r,q[1])
		at+=r.size.x+4
# Shown and not to be chosen now.
static func off(p,r:Rect2,text:String):
	p.sheet(r,p.KEY,Color(0,.02,.03,.3))
	p.say(text,r.get_center().x,r.get_center().y,15,Look.OFF,700,.5,r.size.x-8.)

# What will come later: no key, only its place.
static func later(p,r:Rect2,text:String):
	p.sheet(r,p.KEY,Color(0,.02,.03,.16))
	p.say(text,r.get_center().x,r.get_center().y-8,15,Look.OFF,700,.5)
	p.say("скоро",r.get_center().x,r.get_center().y+11,12,Look.OFF,600,.5)

# The map from above; the seats wear the colours of those who play.
static func picture(p,l,at:Vector2,side:float,seats=null):
	var m=l.maps[l.shown_map()]
	var t=l.preview(l.shown_map())
	if t: p.picture_round(t,Rect2(at,Vector2(side,side)),p.CARD)
	else:
		var ground:Color=p.PageMaps.GROUND.get(m.biome,Color("5a7a35"))
		p.sheet(Rect2(at,Vector2(side,side)),p.CARD,ground,ground.darkened(.3))
	var live=l.playing()
	if seats==null: seats=l.seating() if live.size()<=m.places.size() else []
	for i in seats.size():
		var c:Color=colour(l,i,live[i].faction)
		var q=at+m.places[m.hqs.find(seats[i])]*side
		var dot=Rect2(q-Vector2(17,17),Vector2(34,34))
		p.halo(dot,17,Color(c,.7),14.)
		p.sheet(dot,17,Color(c.darkened(.45),.95))
		p.rim(dot,17,c.lightened(.3),c,2.)
		var emblem=l.entrant().get("emblem") if i==1 and l.rival()!="" else null
		if emblem: p.draw_texture_rect(emblem,p.big(Rect2(q-Vector2(13,13),Vector2(26,26))),false)
		else: p.art("element_"+live[i].faction,q,24)

static func place(p,l):
	var m=l.maps[l.shown_map()]
	var held:bool=l.rival()!=""       # the map of the tournament, not to be changed
	var at=map_at(p)
	var mid=at.x+240
	p.slab(Rect2(at.x-20,at.y-20,520,744),24.,Look.own(),.1,.15)
	picture(p,l,at,480.)
	if not held: p.zone(Rect2(at,Vector2(480,480)),"maps","","",func(_e): p.act("maps"))
	if p.hot=="maps" and not held: p.rim(Rect2(at,Vector2(480,480)),p.CARD,Color(1,1,1,.8),Color(1,1,1,.4),2.)
	p.say(m.name,mid,at.y+516,30,Look.TXT,800,.5)
	p.say("мест %d  ·  %s"%[m.seats,m.size],mid,at.y+546,14,Look.label(),700,.5,470)
	if held: off(p,Rect2(at.x,at.y+640,480,56),"Карта турнира, другая вернётся с другим соперником")
	else: p.option(Rect2(at.x,at.y+640,480,56),"maps","Другая карта, всего %d"%(l.maps.size()-int(l.maps.any(func(q): return q.id==Lobby.RANDOM))),false,19)
	# what it is about, in two lines
	var lines=[""]
	for w in m.note.split(" "):
		if lines[-1]!="" and p.width(lines[-1]+" "+w,16,500)>470.: lines.append(w)
		else: lines[-1]=(lines[-1]+" "+w).strip_edges()
	for i in lines.size(): p.say(lines[i],mid,at.y+582+i*24,16,Look.DIM,500,.5)
