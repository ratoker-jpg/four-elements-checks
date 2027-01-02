extends "res://rts/ui/pane.gd"
# The board over a match that is watched (brief 424): a row for each side, between them who is ahead and by how much. The
# screen of a replay and a live match of bots feed it alike:
#   {"rows":[{team,name,sub,ink,emblem,buffs:[{buff,left,bad}],army,iron,green,tanks,killed,lost,income,rough,diggers,tier,minerals,elements}],
#    "lead":{name,ink,even,by,times,since,shares:[one a side]}, "on":team whose eyes, "rate":minerals an element counts for}
# A number that is not known is null or below zero: a dash. Digits stand in columns of their own, nothing moves when they change.
const Names=preload("res://rts/names.gd")
const Feed=preload("res://rts/ui/feed.gd")
const NAME=316.
const SMALL=.8                 # pixels in a unit: under it the small words are larger than their share (Look.MIN_PX)
const COLUMNS=[["army","Армия",142,30,800],["tanks","Танков",88,23,700],["killed","Убито",84,23,700],["lost","Потеряно",110,23,700],["income","Доход в мин.",126,23,700],
	["diggers","Сборщики",98,20,600],["tier","Тир",58,23,800],["minerals","Минералы",104,20,600],["elements","Элементы",100,20,600]]
const TIPS={"army":"Сколько стоят все живые танки: корпус, пушка и купленная прокачка. Элемент считается за %d минералов.","tanks":"Живых танков сейчас.","killed":"Сколько танков соперника уничтожено с начала партии.",
	"lost":"Цена всего, что уничтожил соперник: танки, здания, рабочие. В минералах.","income":"Все полученные минералы в минуту: добыча, обмен и награды. Среднее за %d с.","diggers":"Машин, которые возят руду.",
	"tier":"Уровень штаба: от него зависит, какие танки и здания доступны.","minerals":"Минералы в кармане прямо сейчас.","elements":"Элементы в кармане прямо сейчас."}
const ROUGH=" В этой старой записи самого дохода нет: он восстановлен по кошельку и покупкам, может быть на десятую часть меньше настоящего."
const NO_KILLS=" В этой записи не сказано, чей был выстрел: прочерк."
const Paint=preload("res://rts/paint.gd")
var chosen:Callable            # (team) a row was pressed
var head:=20.
var tall:=40.
var strip:=32.

func k()->float: return hud.k()          # its keeper is the screen of the pages, in a replay and over a match

func measure():
	var n:int=data.rows.size()
	tall=40. if n<=2 else 36.
	var w:=NAME+24.
	for c in COLUMNS: w+=c[2]
	units=Vector2(w,8.+head+n*tall+strip+8.)
	plain()
func row_y(i:int)->float: return 8.+head+i*tall+(strip if data.rows.size()==2 and i==1 else 0.)
static func buffs_of(sim,team:int)->Array: return sim.objects.active(team).slice(0,3).map(func(b): return {"buff":b.buff,"left":ceili(b.left),"bad":b.bad})
static func amount(v:float)->String:
	var s:=str(absi(roundi(v)))
	if s.length()>3: s=s.left(-3)+" "+s.right(3)
	return s

func paint():
	if data==null: return
	slab(Rect2(Vector2.ZERO,units),PLATE,Color(.35,.55,.62),.82)
	var x:=12.+NAME
	for c in COLUMNS:
		say(c[1],x+c[2]-12.,8.+head*.5,13,Look.DIM,600,1.)
		x+=c[2]
	for i in data.rows.size(): side(data.rows[i],row_y(i))
	lead(8.+head+(tall if data.rows.size()==2 else tall*data.rows.size()))
	if hot.begins_with("col:"): hint(hot.get_slice(":",1),hot.get_slice(":",2).to_int())

func side(q:Dictionary,y:float):
	var r:=Rect2(8.,y,units.x-16.,tall-2.)
	var on:bool=data.get("on",-1)==q.team
	sheet(r,KEY,Color(q.ink,.26 if on else .13),Color(q.ink,.10 if on else .03))
	if on: rim(r,KEY,Color(q.ink,.9),Color(q.ink,.4),1.6)
	sheet(Rect2(r.position+Vector2(5.,6.),Vector2(5.,r.size.y-12.)),2.5,q.ink)
	var mid:=r.get_center().y
	var x:=r.position.x+18.
	if q.get("emblem"):
		picture(q.emblem,Rect2(x,mid-15.,30.,30.))
		x+=38.
	var light:Color=q.ink.lerp(Color.WHITE,.30)
	var room:=NAME-x
	# the buffs of the flanks that work for it or against it: the sign and the seconds left
	var bx:=8.+NAME
	for b in q.get("buffs",[]):
		bx-=46.
		command("buff_"+b.buff,Vector2(bx+11.,mid),26.)
		num(str(b.left),bx+25.,mid,13,Look.ENERGY if b.bad else Look.TXT,700)
		room-=46.
	if q.get("sub","")!="" and (k()<SMALL or tall<40.):      # two lines would touch: one after another
		var w:=say(q.name,x,mid,19,light,800,0.,room)
		if room-w>60.: say(q.sub,x+w+10.,mid+1.,13,Look.DIM,500,0.,room-w-16.)
	elif q.get("sub","")!="":
		say(q.name,x,mid-6.,19,light,800,0.,room)
		say(q.sub,x,mid+11.,12,Look.DIM,500,0.,room)
	else: say(q.name,x,mid,21,light,800,0.,room)
	zone(Rect2(r.position,Vector2(NAME,r.size.y)),"side:%d"%q.team,"","",func(_e): if chosen.is_valid(): chosen.call(q.team))
	x=12.+NAME
	for c in COLUMNS:
		var v=q.get(c[0])
		var words:="–"
		if c[0]=="tier": words="Т%d"%v
		elif v!=null and v>=0.: words=("≈" if c[0]=="income" and q.get("rough",false) else "")+amount(v)
		num(words,x+c[2]-12.,mid,c[3],Look.TXT if c[0]!="minerals" and c[0]!="elements" else Color(Look.TXT,.86),c[4],1.)
		zone(Rect2(x,r.position.y,c[2],r.size.y),"col:%s:%d"%[c[0],q.team],"","",func(_e): if chosen.is_valid(): chosen.call(q.team))
		x+=c[2]

# How every side is called: a bot of the tournament by its name and round, a computer by its level, else by its colour.
# sides: [{faction, who}]. Gives team -> {name, sub, short, emblem}.
static func who_plays(sides:Array,plates:=Paint.plates)->Array:
	var out:=[]
	for n in sides.size():
		var colour:String=Look.TITLES[sides[n].faction]
		var plate:Array=plates.filter(func(p): return p.team==n)
		var q:={"emblem":null}
		if plate and plate[0].sub!="": q={"name":plate[0].sub,"sub":plate[0].title,"short":plate[0].sub.get_slice(",",0),"emblem":plate[0].emblem}
		else:
			var level:=str(sides[n].get("who",""))
			q.name=str({"easy":"Лёгкий","medium":"Средний","hard":"Сложный"}.get(level.get_slice(".",0),level.left(1).to_upper()+level.substr(1)))
			q.sub=colour if level!="" else ""
			if level=="": q.name=colour
			q.short=q.name
		q.same=q.short
		out.append(q)
	# two of one name are told apart by the round, else by the colour
	for n in out.size():
		var twins:=range(out.size()).filter(func(m): return m!=n and out[m].same==out[n].same)
		if twins.is_empty(): continue
		out[n].short=out[n].sub if twins.any(func(m): return out[m].name==out[n].name) and out[n].sub!="" else out[n].name
	return out

# Who is ahead, in words, over the two armies laid end to end.
func lead(y:float):
	var q:Dictionary=data.lead
	var r:=Rect2(12.,y+strip-9.,units.x-24.,5.)
	var sum:=0.
	for v in q.shares: sum+=v
	sheet(r,2.5,Color(0,.02,.03,.5))
	var x:=r.position.x
	if sum>0.:
		for i in q.shares.size():
			var w:float=r.size.x*q.shares[i]/sum
			if w>3.: sheet(Rect2(x+1.,r.position.y,w-2.,5.),2.5,data.rows[i].ink)
			x+=w
	# the middle of the bar: whoever reaches over it is ahead
	if q.shares.size()==2: rect(Rect2(units.x*.5-1.,r.position.y-3.,2.,11.),Color(1,1,1,.8))
	var words:="Армий пока нет" if sum<=0. else ("Армии почти равны" if q.even else "Впереди %s: армия дороже на %s%s, ведёт с %s"%[q.name,amount(q.by),"" if q.times>=10. else " (в %s раза)"%Look.comma(q.times),Look.clock(q.since)])
	say(words,units.x*.5,y+strip*.5-5.5,16,Look.TXT if q.even or sum<=0. else q.ink.lerp(Color.WHITE,.30),800,.5,units.x-40.)

# What a column means, under the board.
func hint(what:String,team:int):
	var words:String=TIPS[what]
	if what=="army": words=words%roundi(data.rate)
	if what=="income": words=words%preload("res://rts/replay/story.gd").SPAN
	if what=="tier" and Feed.SRules.lab_tiers(Feed.econ): words="Что изучено в лаборатории: от этого зависит, какие танки и здания доступны."
	var q:Dictionary=data.rows.filter(func(r): return r.team==team)[0]
	if what=="income" and q.get("rough",false): words+=ROUGH
	if what=="killed" and q.killed==null: words=words.trim_suffix(".")+"."+NO_KILLS
	var more:=""
	if what=="army" and q.army>0.: more="%s: %s и %s"%[q.name,Names.minerals(roundi(q.iron)),Names.elements(roundi(q.green))]
	var lines:=laid(words,430.,15,4)
	if more!="": lines.append(more)
	var x:=12.+NAME
	for c in COLUMNS:
		if c[0]==what: x+=c[2]*.5
		if c[0]==what: break
		x+=c[2]
	var w:=0.
	for s in lines: w=maxf(w,width(s,15,600))
	w+=28.
	var r:=Rect2(clampf(x-w*.5,0.,units.x-w),units.y+8.,w,16.+lines.size()*21.)
	sheet(r,CARD,Color(.02,.07,.09,.96))
	rim(r,CARD,Color(1,1,1,.3),Color(1,1,1,.1))
	for i in lines.size(): say(lines[i],r.position.x+14.,r.position.y+18.+i*21.,15,q.ink.lerp(Color.WHITE,.3) if more!="" and i==lines.size()-1 else Look.TXT,600)
