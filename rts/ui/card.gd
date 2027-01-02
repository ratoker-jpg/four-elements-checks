extends "res://rts/ui/pane.gd"
# The middle plate: what is selected. data is the "card" of the interface state (see feed.gd for the fields).
const Actions=preload("res://rts/ui/actions.gd")
const CHIP=250.
const SMALL=128.

const Feed=preload("res://rts/ui/feed.gd")
const QUALITIES=[["hp","Прочность"],["fire","Урон/с"],["speed","Ход"],["reach","Дальность"]]
var before={}              # qualities before the last choice, shown for a while as the difference
var before_till=0.
var kit=""

func own()->Color: return Look.coat(data.get("team",Look.me))
func accent()->Color: return own() if data else Look.own()
func face_of(): return data.kind+str(data.get("title","")) if data.kind in ["building","worker","deposit"] else data.kind

func measure():
	match data.kind:
		"army": units=Vector2(24+(data.types.size()*CHIP if data.types.size()<4 else mini(6,data.types.size())*SMALL),112 if data.types.size()<4 else 104)
		"tank": units=Vector2(716 if with_perks() else 620,112)
		"worker": units=Vector2(660 if data.get("what") and data.what.get("minerals",0) else 580 if data.get("what") or data.get("cargo") else 350,88)
		"factory": units=Vector2(800,176)
		"hq": units=Vector2(790,136)
		"building": units=Vector2(672 if data.get("facts",[]) or data.get("build",-1.)>=0. else 430,108)
		"deposit": units=Vector2(450,88)
		"late": units=Vector2(800,118)
	plain()

func paint():
	plate()
	call(data.kind)

# Levels M1..M3 as three small lamps.
func dots(x:float,y:float,n:int,c:=Look.TXT):
	for i in 3:
		var r=Rect2(x+i*11,y-3,8,6)
		if i<n: halo(r,3,Color(own(),.4),4.)
		sheet(r,3,own().lightened(.45) if i<n else Color(0,.02,.03,.45),own() if i<n else Color(0,.02,.03,.30))
func levels(x:float,y:float,q:Dictionary,step:=24.):
	for i in 2:
		var name=["hull_"+q.hull,"gun_"+q.gun][i]
		photo(name,Rect2(x,y+i*step-12,32,24),data.get("team",Look.me))
		dots(x+37,y+i*step,[q.hull_mod,q.gun_mod][i])

# ---------- tanks ----------
func army():
	if data.types.size()>3:
		many()
		return
	for i in data.types.size():
		var t=data.types[i]
		var x=12+i*CHIP
		var id="type:"+t.type
		var r=back(id,Rect2(x+3,7,CHIP-6,units.y-14),t.active and data.types.size()>1)
		if i and not t.active and not data.types[i-1].active: split(x,18,units.y-18)
		var ready=int(t.get("ready",0))
		var room=CHIP-28
		if ready:
			var s="Улучшить %d"%ready
			# beside a long name only the picture and the number stay, the hint says the rest
			var brief:bool=width(t.name,14,700)>room-width(s,12,800)-26
			if brief: s=str(ready)
			var w=width(s,12,800)+(32 if brief else 18)
			room-=w+8
			var q=Rect2(r.end.x-6-w,r.position.y+5,w,21)
			halo(q,CHIP_,Color(own(),.4),8.)
			sheet(q,CHIP_,own().lightened(.25),own().darkened(.1))
			var ink=Look.ink(data.get("team",Look.me))
			if brief: icon("ready",Vector2(q.position.x+13,q.get_center().y),14,ink)
			say(s,q.get_center().x+(8. if brief else 0.),q.get_center().y,12,ink,800,.5)
		say(t.name,x+16,r.position.y+16,14,Look.TXT,700,0.,room)
		face(t,Rect2(x+6,r.position.y+24,98,73))
		num(str(t.count),x+110,r.position.y+48,30,Look.TXT,800)
		levels(x+168,r.position.y+38,t)
		bar(x+110,r.position.y+76,126,soft(id+"hp",t.hp),own(),7)
		var about:="Клик оставит только их. Прочность %d %%"%roundi(t.hp*100)
		if not data.get("no_xp",false):
			bar(x+110,r.position.y+87,126,t.xp,Look.ENERGY,4)
			about+=", опыт %s"%("набран: пора улучшать" if ready else "%d %%"%roundi(t.xp*100))
		zone(Rect2(x,7,CHIP,units.y-14),id,"%s, %d"%[t.name,t.count],"",func(_e): hud.pick_type(t.type),false,"",about)

# What lies under a type of tanks: nothing, light under the mouse, the colour of the side when it is the active one.
func back(id:String,r:Rect2,on:bool)->Rect2:
	if on or hot==id or held==id: return button_face(r,CARD,id,on,false,own(),.62)
	soft(id+"over",0.)
	soft(id+"on",0.)
	return r

func many():
	for i in mini(6,data.types.size()):
		var t=data.types[i]
		var x=12+i*SMALL
		var id="type:"+t.type
		if i==5 and data.types.size()>6:
			var left=0
			for q in data.types.slice(5): left+=q.count
			say("ещё %d"%left,x+SMALL*.5,units.y*.5,17,Look.TXT,700,.5)
			continue
		var r=back(id,Rect2(x+3,7,SMALL-6,units.y-14),t.active)
		face(t,Rect2(x+5,r.position.y+2,82,61))
		num(str(t.count),r.end.x-8,r.position.y+38,24,Look.TXT,800,1.)
		if t.get("ready",0):
			var q=Rect2(r.end.x-19,r.position.y+6,12,12)
			halo(q,6,Color(Look.ENERGY,.5),7.)
			sheet(q,6,Look.ENERGY.lightened(.2),Look.ENERGY)
		bar(x+13,r.position.y+66,SMALL-26,soft(id+"hp",t.hp),own(),6)
		var about:="Клик оставит только их. Прочность %d %%"%roundi(t.hp*100)
		if not data.get("no_xp",false):
			bar(x+13,r.position.y+76,SMALL-26,t.xp,Look.ENERGY,4)
			about+=", опыт %d %%"%roundi(t.xp*100)
		zone(Rect2(x,6,SMALL,units.y-12),id,"%s, %d"%[t.name,t.count],"",func(_e): hud.pick_type(t.type),false,"",about)

func face(t,r:Rect2):
	var p=hud.portrait(t.hull,t.gun,t.hull_mod,t.gun_mod,data.get("team",Look.me))
	if p: picture(p,r)

func with_perks()->bool: return data.get("perks",[]).any(func(id): return id!="")
# The picture of a perk in force beside the thing it belongs to.
func perk(id:String,c:Vector2,wide:float):
	var dots=maxi(1,roundi(wide*k()))
	var t=Look.drawn(id+"_small",dots)      # a large piece of the drawing, for those that have one
	if t==null: t=Look.drawn(id,dots)
	if t==null: return
	halo(Rect2(c-Vector2(wide,wide)*.36,Vector2(wide,wide)*.72),wide*.36,Color(own(),.28),wide*.2)
	draw_texture(t,(c*k()-t.get_size()*.5).round())
func tank():
	face(data,Rect2(10,8,132,99))
	var more=with_perks()
	var long=386. if more else 290.
	var step=132. if more else 92.
	Actions.hp_line(self,152,26,long,data,own())
	if data.get("team",Look.me)==Look.me:
		if data.get("paid_mods",false):
			var job=data.get("paid_install")
			if job!=null: bar(152,57,long,clampf(1.-job.left/job.time,0.,1.),Look.own(),4)
		else: bar(152,57,long,data.xp,Look.ENERGY,4)
	for i in 2:
		photo(["hull_"+data.hull,"gun_"+data.gun][i],Rect2(152+i*step,68,42,31),data.get("team",Look.me))
		dots(198+i*step,84,[data.hull_mod,data.gun_mod][i])
		if more and data.perks[i]!="":
			var id:String=data.perks[i]
			perk(id,Vector2(255+i*step,84),40)
			zone(Rect2(233+i*step,63,44,44),"perk:"+id,"Перк: "+Feed.Study.Names.PERKS[id][0],"",Callable(),false,"","Действует на всех таких танках")
	if data.get("team",Look.me)==Look.me and data.get("paid_mods",false):
		var job=data.get("paid_install")
		say("Установка M · %.1f с"%maxf(0.,float(job.left)) if job!=null else "M ставятся за элементы",152+long,57,14,Look.TXT,700,1.)
	elif data.get("team",Look.me)==Look.me:
		var ready:bool=data.get("ready",false)
		var need:int=data.get("xp_need",0)
		var words:String="Пора улучшать" if ready else ("Опыт %d из %d"%[data.get("xp_now",0),need] if need>0 else "Всё улучшено")
		say(words,152+long,84,14,Look.ENERGY if ready else Look.DIM,700,1.,long-(86.+step)-(45. if more else 0.))
		var gives:String=Feed.first_level(data.hull,data.gun,data.hull_mod,data.gun_mod)
		zone(Rect2(152,48,long,14),"xp","Опыт танка","",Callable(),false,"",("Набран: Z улучшит корпус, X пушку. " if ready else "Набрано %d из %d, растёт от урона по врагу. "%[data.get("xp_now",0),need] if need>0 else "Выше — в следующем обновлении. " if Feed.ceiling()<2 else "")+gives)
	split(172+long,16,98)
	facts(190+long,30,124)
	if data.has("run"): zone(Rect2(190+long,44,124,28),"run","Разгон","",Callable(),false,"","С места до полного хода: %s с"%data.run)

# Pairs "what - how much" in a column.
func facts(x:float,y:float,w:float,step:=28.):
	for i in data.get("facts",[]).size():
		var q=data.facts[i]
		var room=w-width(q[1],14,700)-8
		say(q[0],x,y+i*step,14,Look.DIM,500,0.,room)
		say(q[1],x+w,y+i*step,14,Look.TXT,700,1.)

# ---------- workers ----------
func worker():
	photo(data.icon,Rect2(8,4,108,81),data.get("team",Look.me))
	say(data.title,122,32,16,Look.TXT,700)
	if data.count>1: num("×%d"%data.count,322,32,16,Look.TXT,700,1.)
	bar(122,53,200,soft("hp",data.hp/maxf(1.,data.max_hp)),own(),6)
	var q=data.get("what")
	if q or data.get("cargo"): split(342,14,74)
	if q:
		var x=402.
		if photo(q.icon,Rect2(350,14,80,60)): x=436.
		else: command(q.icon,Vector2(374,44),46)
		say(q.title,x,24 if q.get("minerals",0) else 34,15,Look.TXT,700,0.,units.x-x-12)
		say(q.text,x,43 if q.get("minerals",0) else 54,13,Look.DIM,500,0.,units.x-x-8)
		cost(x,64,q.get("minerals",0),q.get("energy",0),Look.TXT,false,q.get("elements",0))
	elif data.get("cargo"):
		var c=data.cargo
		art("mineral",Vector2(374,44),36)
		say("Груз",402,32,15,Look.DIM)
		num("%d / %d"%[c.now,c.full],560,32,15,Look.TXT,700,1.)
		bar(402,53,158,soft("cargo",float(c.now)/c.full),Look.MINERAL,6)

# ---------- the factory: hull, gun, the tank on its stand ----------
func factory():
	var q=data.choice
	picture(hud.podium_view(),Rect2(222,10,258,120))
	say(q.name,352,19,17,Look.TXT,800,.5)
	cells(data.hulls,12,176,"hull_",Feed.tiers.hull)
	cells(data.guns,480,270,"gun_",Feed.tiers.gun)
	qualities()
	levels_()
	var b=Rect2(541,130,249,37)
	var id="cmd:assemble"
	var off=not q.enabled
	if off:
		var lack:bool=q.get("lack",false)
		var push=soft("push",1. if held==id else 0.,.08)
		b.position.y+=push*1.5
		sheet(b,KEY+2,Color(0,.02,.03,.34))
		rim(b,KEY+2,Color(Look.ENERGY,.8) if lack else Look.LINE,Color(Look.ENERGY,.45) if lack else Look.HAIR,1.4)
		# the figures are in the hint
		var why:String=q.get("reason","")
		if why.begins_with("Нет энергии"): why="Мало энергии"
		say(why if why else "Собрать",b.get_center().x,b.get_center().y,15,Look.ENERGY if lack else Look.DIM,700,.5,240)
	else:
		b=main_face(b,KEY+2,id)
		var ink=Look.ink(Look.me)
		var y=b.get_center().y
		say("Собрать",b.position.x+15,y,18,ink,800)
		cost(b.position.x+103,y,q.minerals,q.energy,ink,true,q.get("elements",0))
		key_name("Enter",b.end.x-12,y,13,Color(ink,.8),700,1.)
	var flash=glow("sent:assemble",.35)
	if flash>0.: halo(b.grow(5.*(1.-flash)),KEY+2,Color(Look.own(),flash),16.)
	zone(b,id,"Собрать %s"%q.name,"Enter",func(e): hud.send("assemble",e.shift_pressed),off,q.get("reason",""),"Shift — сразу пять")
	zones[-1].cost={"mineral":q.minerals,"energy":q.energy}
	if data.get("factory_level",0)>0 or q.get("paid_mods",false): zones[-1].cost.merge({"element":q.get("elements",0),"time":q.get("time",0)})

# What level the factory builds at once: the newest one is a little dearer.
func levels_():
	var choice=data.get("choice",{})
	if choice.get("paid_mods",false):
		if data.get("factory_level",0)>0:
			var work=data.get("level_refit")
			var line:String="сборка %s с"%exact_amount(snappedf(float(choice.get("time",0.)),.1))
			if work!=null: line="завод T%d → T%d · %d с"%[data.factory_level,work.to,ceili(work.left)]
			say(line,352,37,12,Look.DIM,700,.5,238)
		for i in 2:
			var part="hull" if i==0 else "gun"
			var selected=int(choice.hull_mod if i==0 else choice.gun_mod)
			var x=224.+i*126.
			say("Корпус" if i==0 else "Пушка",x+61,99,11,Look.TXT,700,.5)
			for option in choice.stage_options[part]:
				var n:int=option.stage
				var id="paid_stage:%s:%d"%[part,n]
				var r=Rect2(x+n*30.,105,28.,23.)
				var off=option.reason!=""
				button_face(r,CHIP_,id,n==selected,off)
				say("M%d"%n,r.get_center().x,r.get_center().y,12,Look.OFF if off else Look.TXT,800,.5)
				zone(r,id,("Корпус M" if part=="hull" else "Пушка M")+str(n),"",func(_e): hud.send(id,false),off,option.reason,"Выбор уровня отдельной детали для нового танка")
		return
	if data.get("factory_level",0)>0:
		var level_job=data.get("level_refit")
		var text="Завод T%d · сборка %.1f с"%[data.factory_level,data.choice.get("time",0.)]
		if level_job!=null: text="T%d → T%d · %d с"%[data.factory_level,level_job.to,ceili(level_job.left)]
		say(text,238,114,14,Look.TXT,700,0.,238)
		return
	var q=data.get("mod")
	if q==null or q.choices.size()<2: return
	for i in q.choices.size():
		var n=int(q.choices[i])
		var id="modification:%d"%n
		var r=button_face(Rect2(238+i*52,102,49,26),CHIP_,id,n==int(q.now),false)
		say("M%d"%n,r.get_center().x,r.get_center().y,15,Look.TXT if n==int(q.now) or hot==id else Look.DIM,800,.5)
		zone(Rect2(238+i*52,100,52,30),id,"Собирать сразу M%d"%n,"",func(_e): hud.send(id,false),false,"","Дороже и дольше на %d %%"%roundi(float(q.extra)*100.) if i==q.choices.size()-1 else "По обычной цене")

# Four bars of the chosen tank. What the mouse is on, or what was just changed, shows as the difference.
func qualities():
	var q=data.choice
	var m=int(data.mod.now) if data.get("mod") else 0
	var mh:int=q.get("hull_mod",m)
	var mg:int=q.get("gun_mod",m)
	var is_now=Feed.facts(q.hull,q.gun,mh,mg).values
	var name=q.hull+"/"+q.gun
	if kit!=name:
		if kit!="":
			before=Feed.facts(kit.get_slice("/",0),kit.get_slice("/",1),mh,mg).values
			before_till=now+2.6
		kit=name
	var from=before if now<before_till and moving() else is_now
	var to=is_now
	if hot.begins_with("cmd:hull_"): to=Feed.facts(hot.trim_prefix("cmd:hull_"),q.gun,0 if q.get("paid_mods",false) else mh,mg).values
	elif hot.begins_with("cmd:gun_"): to=Feed.facts(q.hull,hot.trim_prefix("cmd:gun_"),mh,0 if q.get("paid_mods",false) else mg).values
	if to!=is_now: from=is_now
	elif from!=is_now: restless=true
	var top=Feed.best(maxi(mh,mg))
	for i in 4:
		var id=QUALITIES[i][0]
		var x=16.+i*131
		var w=119.
		var a=from[id]/top[id]*w
		var b=soft("q:"+id,to[id]/top[id],.18)*w
		var more=to[id]-from[id]
		var words=func(v): return Look.comma(v) if id=="speed" else str(roundi(v))
		if words.call(to[id])==words.call(from[id]): more=0.
		var c=Look.TXT if more==0. else (Look.own() if more>0. else Look.ENERGY)
		say(QUALITIES[i][1],x,143,12,Look.label(),600,0.,w-width(words.call(to[id]),17,800)-6.)
		say(words.call(to[id]),x+w,142,17,c,800,1.)
		if absf(a-b)>.4 and more!=0.:
			bar(x,156,w,maxf(a,b)/w,Look.own() if b>a else Look.ENERGY,6)
			sheet(Rect2(x,156,maxf(6.,minf(a,b)),6),3,Look.TXT,Color("cfdcdf"))
		else: bar(x,156,w,b/w,Color("e4eef0"),6)
		# under the bar of the speed: how long it takes to get there
		if id=="speed": say("с места за %s с"%Look.comma(to.run),x+w,170,11,Look.DIM,600,1.,w)

# The rows are the levels. A closed level is one thin row of shadows with one lock.
func cells(list:Array,x:float,w:float,prefix:String,need:Dictionary):
	var open=0
	for t in [1,2,3]: open+=int(t<=data.tier)
	var tall=(115.-4.*2.-30.*(3-open))/open
	var y=10.
	for t in [1,2,3]:
		var row=list.filter(func(q): return int(need[q.id])==t)
		var shut:bool=t>data.tier
		var h=30. if shut else tall
		if shut: icon("lock",Vector2(x+7,y+h*.5),14,Look.DIM)
		say("T%d"%t,x+(17 if shut else 2),y+h*.5,12,Look.DIM,700)
		if shut and Tank.Edition.friend():
			var r=Rect2(x+36,y,w-4,h)
			say("появится в обновлениях",r.get_center().x,r.get_center().y,13,Look.DIM,600,.5,r.size.x)
			zone(r,"later:"+prefix+str(t),", ".join(row.map(func(q): return q.name)),"",Callable(),true,"появится в обновлениях")
			y+=h+4.
			continue
		var step=w/row.size()
		for i in row.size(): cell(row[i],Rect2(x+36+i*step,y,step-4,h),prefix,shut)
		y+=h+4.

func cell(q:Dictionary,r:Rect2,prefix:String,shut:bool):
	var id="cmd:"+prefix+q.id
	var off:bool=shut or not q.get("enabled",true)
	var on=soft(id+"on",1. if q.get("selected",false) else 0.)
	var over=soft(id+"over",1. if hot==id else 0.,.12)
	# the level is there, the laboratory has not opened it yet: a click leads there
	if q.get("study","") and not shut:
		study_cell(q,r,prefix,id,over)
		return
	if shut:
		if over>0.: rim(r,CHIP_,Color(Look.ENERGY,.5*over))
		photo(prefix+q.id,r.grow_individual(0,1,0,1),-1,Look.SHADE.lerp(Color(.62,.68,.71),over*.6))
	else:
		r=button_face(r,KEY,id,q.get("selected",false),off)
		var named=r.size.x>=80. and r.size.y>40.
		var got:String=q.get("perk","")
		var mark=(34. if r.size.x>=70. else 26.) if got else 0.
		photo(prefix+q.id,Rect2(r.position+(Vector2(20,1) if named else Vector2(18,2)),r.size-(Vector2(24,16) if named else Vector2(21,4))-Vector2(mark*.7,0)),-1,Color.WHITE)
		if got: perk(got,Vector2(r.end.x-mark*.5-3,r.position.y+minf(r.size.y*.5,mark*.5+4)),mark)
		if named: say(q.name,r.position.x+8,r.end.y-12,12,Look.TXT,700)
		say(q.key,r.position.x+7,r.position.y+11,12,Look.TXT,700)
		# a part that costs elements too says how many before it is picked (rules with parts_cost)
		var part:int=q.get("part_elements",0)
		if part>0:
			var low:bool=got!="" or not named
			var at:=Vector2(r.end.x-5,r.end.y-9 if low else r.position.y+10)
			say(str(part),at.x,at.y,11,Look.TXT,800,1.)
			art("element",Vector2(at.x-width(str(part),11,800)-7,at.y),13)
		# on a small screen a long name does not fit into a cell of five: better none than half of it, the hint has it whole
		if hud.labels and not named and Look.font(700).get_string_size(q.name,HORIZONTAL_ALIGNMENT_LEFT,-1,SMALLEST).x/k()<=r.size.x-2:
			least=9
			say(q.name,r.get_center().x,r.end.y-8,11,Look.TXT,700,.5,r.size.x-2)
			least=Look.MIN_PX
	zone(r,id,q.name,"" if shut else q.key,func(_e): hud.send(prefix+q.id,false),off,q.get("reason",""),("" if shut and int(Feed.tiers["hull" if prefix=="hull_" else "gun"][q.id])>Feed.ceiling() else "После T%d откроешь в лаборатории"%int(Feed.tiers["hull" if prefix=="hull_" else "gun"][q.id]) if data.get("tech",false) and not data.get("lab_tiers",false) else ("Сначала изучи T%d в лаборатории"%int(Feed.tiers["hull" if prefix=="hull_" else "gun"][q.id]) if data.get("lab_tiers",false) else "Изучается в штабе")) if shut else Feed.Study.perk_words(q.get("perk","")))
	zones[-1].cost={"mineral":q.minerals,"element":q.get("part_elements",0),"energy":q.get("energy",0)}
	zones[-1].about=Feed.ROLES.get(q.id,"")

func study_cell(q:Dictionary,r:Rect2,prefix:String,id:String,over:float):
	sheet(r,KEY,Color(1,1,1,.05+.07*over),Color(1,1,1,.02+.04*over))
	rim(r,KEY,Color(1,1,1,.18+.4*over),Color(1,1,1,.06+.2*over))
	photo(prefix+q.id,r.grow_individual(-12,-1,-2,-9),-1,Look.SHADE.lerp(Color(.72,.78,.81),over*.6))
	# what opening it takes: elements, minerals or both
	var right:=r.end.x-6
	for price_ in [["element",int(q.get("elements",0))],["mineral",int(q.get("open_minerals",0))]]:
		if price_[1]<=0: continue
		var n:=str(price_[1])
		say(n,right,r.end.y-10,13,Look.TXT,800,1.)
		right-=width(n,13,800)+8
		art(price_[0],Vector2(right,r.end.y-10),15)
		right-=10
	icon("lock",Vector2(r.position.x+10,r.position.y+11),14,Look.DIM)
	zone(r,id,q.name,"",func(_e): hud.to_lab(q.id,"hulls" if prefix=="hull_" else "guns"),false,"","Клик: открыть в лаборатории")
	zones[-1].cost={"mineral":int(q.get("open_minerals",0)),"element":int(q.get("elements",0))}
	zones[-1].about=Feed.ROLES.get(q.id,"")

# ---------- headquarters ----------
func hq():
	if data.has("level"):
		hq_levels()
		return
	photo("hq%d"%data.tier if data.tier>1 else "hq",Rect2(8,14,136,102))
	Actions.hp_line(self,150,58,196,data,own())
	split(366,14,122)
	var r=data.get("research")
	var n=data.get("next")
	var tier=r.tier if r else (n.tier if n else data.tier)
	var later:bool=n!=null and n.get("later",false)
	ring(Vector2(428,68),44,soft("research",r.progress if r else (0. if n else 1.),.2))
	say("T%d"%tier,428,68 if later or n==null else 61,26,Look.DIM if later else Look.TXT,700,.5)
	if r: num("%d с"%ceili(r.left),428,84,14,Look.TXT,600,.5)
	elif n and not later: say("%d с"%n.time,428,84,14,Look.DIM,600,.5)
	if n==null:
		say("Все уровни изучены",494,68,17,Look.TXT,600)
		return
	if later:
		icon("lock",Vector2(501,22),15,Look.DIM)
		say("T%d будет в следующем обновлении"%n.tier,514,22,14,Look.TXT,600)
	else:
		var x=494+say("Энергия до",494,22,13,Look.DIM,600)+7
		art("energy",Vector2(x+7,22),18)
		num(str(n.cap_to),x+19,22,15,Look.TXT,700)
		if not r: cost(664,22,n.minerals,0,Look.TXT,false,n.elements)
		else: say("изучается",774,22,13,Look.label(),700,1.)
	if later and Tank.Edition.friend():
		say("Техника появится в обновлениях",494,70,15,Look.DIM,600)
		return
	for i in n.hulls.size(): opens("hull_",n.hulls[i],Rect2(494+i*70,34,66,46),r!=null)
	for i in n.guns.size(): opens("gun_",n.guns[i],Rect2(494+i*56,84,54,42),r!=null)

# Profile S: the house grows by its own levels, they open nothing.
func hq_levels():
	var at:int=data.level
	photo("hq%d"%at if at>1 else "hq",Rect2(8,14,136,102))
	Actions.hp_line(self,150,58,196,data,own())
	split(366,14,122)
	var r=data.get("research")
	var n=data.get("next")
	ring(Vector2(428,68),44,soft("research",r.progress if r else (0. if n else 1.),.2))
	say("%d"%(n.tier if n else at),428,61 if n else 68,26,Look.TXT,700,.5)
	if r: num("%d с"%ceili(r.left),428,84,14,Look.TXT,600,.5)
	elif n: say("%d с"%n.time,428,84,14,Look.DIM,600,.5)
	if n==null:
		say("Штаб улучшен до конца",494,68,17,Look.TXT,600)
		return
	say("Штаб: уровень %d"%n.tier,494,26,17,Look.TXT,700)
	var x=494+say("+%d"%n.energy,494,62,17,Look.TXT,700)+4
	art("energy",Vector2(x+9,62),18)
	say("+%d прочности"%n.hp,x+28,62,17,Look.TXT,700)
	if r: say("штаб растёт",494,96,14,Look.label(),700)
	else: cost(494,96,n.minerals,0,Look.TXT,false,n.elements)

func opens(prefix:String,q:Dictionary,r:Rect2,soon:bool):
	photo(prefix+q.id,r,-1,Color.WHITE if soon or hot=="opens:"+q.id else Color(.62,.65,.67))
	zone(r,"opens:"+q.id,q.name,"",Callable(),false,"",Feed.UiState.Economy.LATER if data.next.get("later",false) else ("После T%d откроешь в лаборатории" if data.get("tech",false) else "Откроется вместе с T%d")%data.next.tier)

# ---------- other buildings, own and foreign ----------
func building():
	var raw=data.get("build",-1.)>=0.
	photo(data.icon,Rect2(14,9,118,89),data.get("team",Look.me),Color(.55,.6,.63) if raw else Color.WHITE)
	Actions.hp_line(self,146,44,264,data,own())
	if units.x<500: return
	split(430,14,94)
	if raw:
		ring(Vector2(480,54),30,soft("build",data.build))
		num("%d %%"%int(data.build*100),480,54,15,Look.TXT,700,.5)
		say("Строится",528,54,15,Look.TXT,600)
		return
	facts(450,26,204,23)
	if data.get("work",-1.)>=0.: bar(450,91,204,soft("work",data.work),Look.own(),5)

# ---------- the buildings of T3 ----------
# On the right what it is ready for: the charges of the trade, the time till the blast, the strength of the generator.
func late():
	var q=data.late
	photo(data.icon,Rect2(12,8,128,98),data.get("team",Look.me))
	Actions.hp_line(self,154,48,310,data,own())
	split(484,14,104)
	match q.kind:
		"workshop":
			if q.get("perks",false): told_("Доступны перки","Изучай перк и прибавку","в лаборатории",504)
			else: told_("M3 открыт","Пока цех стоит, танки могут","дорасти до M3",504)
		"market":
			for i in int(q.most):
				var c=Vector2(530+i*58,44)
				var wait_=i-int(q.charges)
				if wait_<0:
					ring(c,21,1.,own(),4.)
					art("element",c,24)
				else:
					var part:float=q.share[wait_]
					ring(c,21,soft("charge%d"%i,part,.2),Look.MINERAL,4.)
					num(str(ceili(q.waiting[wait_])),c.x,c.y,17,Look.TXT,700,.5)
			say("Все обмены готовы" if int(q.charges)==int(q.most) else ("Готово обменов: %d"%int(q.charges) if int(q.charges) else "Обмены восстанавливаются"),506,90,16,Look.TXT,700)
		"reactor":
			if q.get("reusable",false):
				if not data.own:
					told_("Форсаж активен" if q.fire else "Не активен","Многоразовый реактор","Не взрывается",504)
				elif q.fire:
					ring(Vector2(542,59),37,soft("burn",q.left/maxf(.001,q.time),.2),Look.ENERGY,7.)
					num(str(ceili(q.left)),542,59,28,Look.TXT,800,.5)
					told_("Форсаж ещё %d с"%ceili(q.left),"Ускоряет зданий: %d"%int(q.near),"Потом перегрев, без взрыва",600)
				elif q.chill_left>0.:
					told_("Перегрев %d с"%ceili(q.chill_left),"Ускоренные здания замедлены","До запуска %d с"%ceili(q.rest),504)
				elif q.rest>0.:
					told_("Перезарядка %d с"%ceili(q.rest),"Здания снова работают","После перезарядки можно включить",504)
				else: told_("Готов к запуску","Ускорит зданий рядом: %d"%int(q.near),"%d с, без взрыва"%int(q.time),504)
			elif not data.own and not q.fire: told_("Не горит","Когда запустят, ускорит здания","и через %d с взорвётся"%int(q.get("time",90)),504)
			elif not q.fire: told_("Готов к запуску","Ускорит зданий рядом: %d"%int(q.near),"%d с, потом взрыв"%int(q.get("time",90)),504)
			elif not data.own: told_("Горит","Скоро взорвётся и заденет","всех вокруг",504)
			else:
				var soon:bool=q.left<=q.warn
				ring(Vector2(542,59),37,soft("burn",q.left/q.time,.2),Color("ff7a4d") if soon else Look.ENERGY,7.)
				num(str(ceili(q.left)),542,59,28,Look.TXT,800,.5)
				told_("До взрыва %d с"%ceili(q.left),"Ускоряет зданий: %d"%int(q.near),"Погасить нельзя",600)
		"shield":
			ring(Vector2(542,59),37,soft("charge",q.share,.2),own() if q.rest<=0. else Look.MINERAL,7.)
			if q.rest<=0.: icon("ward",Vector2(542,59),36)
			else: num(str(ceili(q.rest)),542,59,28,Look.TXT,800,.5)
			told_("Щит готов" if q.rest<=0. else "Набирает силу","%d танкам по %d прочности"%[q.tanks,q.strength],"держится %d с"%q.life,600)
func told_(head:String,a:String,b:String,x:float):
	var room=units.x-x-14
	say(head,x,32,19,Look.TXT,800,0.,room)
	say(a,x,61,15,Look.DIM,600,0.,room)
	say(b,x,84,15,Look.DIM,600,0.,room)

func deposit():
	photo("deposit",Rect2(10,5,96,72))
	say(data.title,116,30,16,Look.TXT,700)
	if data.endless or data.full: num("не кончается" if data.endless else str(data.left),434,30,16,Look.TXT,700,1.)
	bar(116,50,318,1. if data.endless or not data.full else float(data.left)/maxf(1.,data.full),Look.MINERAL,6)
	say(data.note,116,70,13,Look.DIM)
