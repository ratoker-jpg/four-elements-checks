extends RefCounted
# The small plates of the edges: resources, menu and clock, what waits for the player, groups, short messages, hints.
const Pane=preload("res://rts/ui/pane.gd")
const Look=preload("res://rts/ui/skin.gd")
const Feed=preload("res://rts/ui/feed.gd")

# ---------- right top: minerals, element, energy, level ----------
class Resources extends Pane:
	const TALL=49.
	const BIG=24.
	const GAP=43.                 # from the left side of a cell to its words
	func _init(): rises=Vector2(0,-14)
	func room(digits:int,word:String)->float: return GAP+maxf(digit(BIG,800)*digits,width(word,12,700))+7.
	# who takes the energy: name, picture, colour. The colours are of one warm family
	const PARTS=[["buildings","Здания","build",Look.ENERGY],["workers","Рабочие","person",Color("fff3cf")],["tanks","Танки","army",Color("ff9152")],["ordered","Заказано","clock",Color("b9c6cb")]]
	const PART=42.
	func energy_room()->float:
		var n=2 if data.energy==null else str(maxi(int(data.energy.cap),int(data.energy.used))).length()
		var digits:float=digit(BIG,800)*n+width("/",18,500)+digit(18,600)*n
		if data.get("lab_tiers",false): digits=maxf(digits,width(energy_word(),12,700))      # the longer word of Profile S; the other rules keep their plate
		return GAP+digits+14.+PART*4+8.
	# Profile S: used on the left of the slash, to be had on the right, and over them the ceiling all sides share.
	func energy_word()->String:
		return "Энергия · потолок %d"%int(data.energy.cap) if data.get("lab_tiers",false) and data.energy!=null else "Энергия"
	func raw_room()->float: return GAP+maxf(digit(BIG,800)*maxi(3,str(data.raw.waiting).length())+5.+width("за полцены",12,700),width("Сырьё",12,700)+8.+width("+000/мин",12,700))+8.
	func measure():
		# the room for digits is fixed: the plate never moves because of a number
		units=Vector2(6+(raw_room()+13. if data.raw else 0.)+room(maxi(4,(exact_amount(data.minerals) if data.get("paid_mods",false) else str(int(data.minerals))).length()),"Минералы")+room(maxi(3,(exact_amount(data.elements) if data.get("paid_mods",false) else str(int(data.elements))).length()),"Элемент")+energy_room()+54,TALL)
		plain()
	# A number that counts to its value, amber for a moment when it was not enough.
	func cell(id:String,art_:String,word:String,value:float,x:float,w:float):
		var short=minf(1.,glow("lack:"+id,.9)*2.)
		if short>0.: rim(Rect2(x+3,5,w-6,TALL-10),CARD,Color(Look.ENERGY,short),Color(Look.ENERGY,short),2.)
		if id=="minerals": command("mineral",Vector2(x+23,TALL*.5),37+short*4.)
		else: art(art_,Vector2(x+23,TALL*.5),33+short*4.)
		say(word,x+GAP,14,12,(Look.MINERAL if id=="minerals" else Look.label()),700)
		num(exact_amount(value) if data.get("paid_mods",false) else str(roundi(soft(id,value,.35))),x+GAP,33,BIG,Look.TXT.lerp(Look.ENERGY,short),800)
	func paint():
		plate()
		var x=4.
		if data.raw:
			raw(x,raw_room())
			x+=raw_room()+13.
		var w=room(maxi(4,(exact_amount(data.minerals) if data.get("paid_mods",false) else str(int(data.minerals))).length()),"Минералы")
		cell("minerals","mineral","Минералы",float(data.minerals) if data.get("paid_mods",false) else int(data.minerals),x,w)
		zone(Rect2(x,0,w,TALL),"minerals","Минералы","",Callable(),false,"","Сборщик копает сырьё, сепаратор делает из него минералы")
		x+=w
		split(x,10,TALL-10)
		w=room(maxi(3,(exact_amount(data.elements) if data.get("paid_mods",false) else str(int(data.elements))).length()),"Элемент")
		cell("elements","element","Элемент",float(data.elements) if data.get("paid_mods",false) else int(data.elements),x,w)
		zone(Rect2(x,0,w,TALL),"elements","Элемент фракции","",Callable(),false,"","Понадобится в следующем обновлении. Его даёт сепаратор" if Feed.ceiling()<2 else "Нужен для T2, T3 и лаборатории. Его даёт сепаратор")
		x+=w
		split(x,10,TALL-10)
		energy(x,energy_room())
		x+=energy_room()
		sheet(Rect2(x,7,46,TALL-14),CARD,Color(Look.own().darkened(.55),.9),Color(Look.own().darkened(.68),.9))
		rim(Rect2(x,7,46,TALL-14),CARD,Color(Look.own().lightened(.35),.8),Color(Look.own(),.3))
		say("T%d"%data.tier,x+23,TALL*.5,19,Look.TXT,800,.5)
		zone(Rect2(x-4,0,54,TALL),"tier","%s, уровень T%d"%[Look.TITLES[Look.sides[Look.me]],data.tier],"",Callable(),false,"","Уровень последний" if data.tier>=3 else ("T%d будет в следующем обновлении"%(data.tier+1) if data.tier>=Feed.ceiling() else ("T%d изучают в лаборатории"%(data.tier+1) if data.get("lab_tiers",false) else "Следующий уровень изучают в штабе")))
		# the numbers of an open hint follow the match
		if hot in ["raw","energy"] and hud.hint.visible: hud.tip.call_deferred(self,zone_of(hot))
	# What lies before the separators and how much is dug a minute; an arrow leads to what comes out of it.
	func raw(x:float,w:float):
		var q=data.raw
		var over=soft("piled",1. if q.piled or q.stalled else 0.,.5)
		if over>0.:
			sheet(Rect2(x+3,5,w-6,TALL-10),CARD,Color(Look.ENERGY.darkened(.72),.5*over),Color(Look.ENERGY.darkened(.82),.5*over))
			rim(Rect2(x+3,5,w-6,TALL-10),CARD,Color(Look.ENERGY,.6*over),Color(Look.ENERGY,.28*over),1.4)
		command("ore",Vector2(x+23,TALL*.5),36)
		say("Сырьё",x+GAP,14,12,Look.RAW,700)
		say("+%d/мин"%q.digging,x+w-8,14,12,Look.TXT,700,1.)
		num(str(roundi(soft("waiting",q.waiting,.35))),x+GAP,33,BIG,Look.TXT,800)
		say(("помалу" if q.get("r2",false) else "за полцены") if q.separators==0 else ("стоит" if q.stalled else ("копится" if q.piled else "ждёт")),x+w-8,34,12,Look.DIM.lerp(Look.ENERGY,over),700 if over>0. else 600,1.)
		icon("right",Vector2(x+w+6,TALL*.5),14,Color(Look.TXT,.55))
		zone(Rect2(x,0,w,TALL),"raw","Сырьё")
		var z=zones[-1]
		z.rows=[]
		if q.separators: z.rows.append([null,"Ждёт переработки",str(q.waiting),""])
		z.rows+=[[null,"Добыто за партию",str(q.mined),""],[null,"Добывают",str(q.digging),"в минуту"],[null,"Привозят",str(q.bringing),"в минуту"]]
		if q.separators: z.rows.append([null,"Перерабатывают",str(q.sorting),"в минуту, могут %d"%q.could])
		if q.separators==0: z.reason="Штаб перерабатывает понемногу и только в минералы: построй сепаратор" if q.get("r2",false) else "Штаб берёт сырьё за полцены и без элемента: построй сепаратор"
		elif q.stalled: z.reason="Сепараторы стоят без энергии: построй станцию"
		elif q.piled: z.reason="Сырьё копится: подними уровень сепаратора или построй ещё" if q.get("r2",false) else "Сепараторы не успевают: строй ещё сепаратор"
		else: z.more="Сепаратор делает из сырья минералы и элемент"
	func energy(x:float,w:float):
		var q=data.energy
		var over:bool=q!=null and q.used>q.supply
		var short=minf(1.,glow("lack:energy",.9)*2.)
		if over: sheet(Rect2(x+4,5,w-8,TALL-10),CARD,Color(Look.ENERGY.darkened(.78),.62),Color(Look.ENERGY.darkened(.86),.62))
		if over or short>0.: rim(Rect2(x+4,5,w-8,TALL-10),CARD,Color(Look.ENERGY,maxf(short,.75 if over else 0.)),Color(Look.ENERGY,maxf(short,.4 if over else 0.)),1.6)
		art("energy",Vector2(x+23,TALL*.5),33)
		var a=x+GAP
		say(energy_word(),a,14,12,Look.ENERGY,700)
		# digits are pinned to the slash: used on the left of it, given on the right
		if q==null:
			say("нет данных",a,34,15,Look.DIM)
			return
		a+=num(str(roundi(soft("used",q.used,.3))),a,33,BIG,Look.ENERGY if over else Look.TXT,800)
		a+=2+say("/",a+1,34,18,Look.DIM,500)
		num(str(int(q.supply)),a+1,34,18,Look.DIM,600)
		# who takes it: a picture and a number for each, under them the same colours along the bar
		var b=x+w-PART*4-6
		var wide=PART*4-4
		var all=maxf(1.,maxf(q.supply,q.used))
		sheet(Rect2(b,31,wide,8),4.,Color(0,.02,.03,.50),Color(0,.02,.03,.36))
		var at=0.
		var last=-1
		for i in 4: if q.parts[PARTS[i][0]][0]>0: last=i
		for i in 4:
			var n=int(q.parts[PARTS[i][0]][0])
			var c:Color=PARTS[i][3]
			icon(PARTS[i][2],Vector2(b+i*PART+7,14),15,c if n else Color(c,.4))
			num(str(n),b+i*PART+17,14,13,Look.TXT if n else Look.OFF,700)
			var long=soft("part"+str(i),n/all*wide,.3)
			if long>.5: sheet(Rect2(b+at,31,maxf(3.,long-(1.5 if i<last else 0.)),8),minf(4.,maxf(1.5,long*.5)),c.lightened(.2),c.darkened(.08))
			at+=long
		# what is taken beyond the mark is not covered by the stations
		if over:
			var mark=b+wide*q.supply/all
			sheet(Rect2(mark-1.5,27,3,16),1.5,Color.WHITE)
		zone(Rect2(x,0,w,TALL),"energy","Энергия: кто сколько берёт")
		var z=zones[-1]
		z.rows=PARTS.map(func(p): return [p[3],p[1],str(int(q.parts[p[0]][0])),q.parts[p[0]][1]])
		z.rows.append([null,"Не хватает" if over else "Свободно",str(absi(int(q.supply)-int(q.used))),""])
		var gives=PackedStringArray()
		if q.parts.hq: gives.append("штаб %d"%q.parts.hq)
		gives.append("станция %d"%q.parts.plant+(" × %d"%q.parts.plants if q.parts.plants!=1 else ""))
		z.rows.append([null,"Доступно" if data.get("lab_tiers",false) else "Дают",str(int(q.supply)),", ".join(gives)])
		if data.get("lab_tiers",false): z.rows.append([null,"Потолок",str(int(q.cap)),"один для всех"])      # Profile S: no T raises it
		else: z.rows.append([null,"Потолок T%d"%data.tier,str(int(q.cap)),"" if data.tier>=Feed.ceiling() else "выше после изучения T%d"%(data.tier+1)])
		if data.get("lab_tiers",false):
			if over: z.reason="Здания и турели стоят: построй электростанцию" if q.supply<q.cap else "Здания и турели стоят: достигнут потолок %d"%int(q.cap)
			elif q.supply<q.cap: z.more="Нужно больше — построй электростанцию: +%d"%int(q.parts.plant)
		elif over: z.reason="Заводы и сепараторы стоят: построй станцию" if q.supply<q.cap else "Заводы и сепараторы стоят, потолок уровня достигнут"

# ---------- left top: menu and clock ----------
class Corner extends Pane:
	func _init(): rises=Vector2(0,-14)
	func measure():
		units=Vector2(114+digit(18,700)*(3 if data.clock.length()<5 else 4)+(0. if not data.get("day") else (74. if data.day.left else 38.)),46)
		plain()
	func paint():
		plate()
		button_face(Rect2(5,5,76,36),CARD,"menu",false,false)
		icon("menu",Vector2(26,23),20)
		say("F10",42,23,12,Look.DIM,700)
		num(data.clock,94,23,18,Look.TXT,700)
		zone(Rect2(0,0,84,46),"menu","Меню и пауза","F10",func(_e): hud.send("menu",false))
		var day=data.get("day")
		var end=units.x-(0. if not day else (74. if day.left else 38.))
		zone(Rect2(84,0,end-84,46),"clock","Время партии")
		if not day: return
		# the hour: what stands in the sky and how long until it changes
		split(end-5,12,34)
		var tint=Color("b9ccff") if day.dark else (Look.ENERGY if day.low else Color("ffe08a"))
		icon("moon" if day.dark else "sun",Vector2(end+14,23),20,tint)
		if day.left: num(day.left,end+30,23,14,Look.DIM if not day.soon else tint,700)
		zone(Rect2(end,0,units.x-end,46),"hour",day.title,"",Callable(),false,"",day.more)

# ---------- left top, under the clock: who stands idle. One press selects and shows ----------
# data: [{id,icon,text,count,more,urgent}]
class Care extends Pane:
	const STEP=40.
	func _init(): rises=Vector2(-14,0)
	func shown()->bool: return data!=null and data.size()>0
	func measure():
		var w=0.
		for q in data: w=maxf(w,width(q.text,14,700)+(22 if q.count>1 else 0))
		units=Vector2(12+48+w+16,data.size()*STEP+8)
		plain()
	func paint():
		plate()
		for i in data.size():
			var q=data[i]
			var id="care:"+q.id
			var r=Rect2(5,5+i*STEP,units.x-10,STEP-2)
			if hot==id or held==id: r=button_face(r,CARD,id,false,false)
			else: soft(id+"over",0.)
			var y=r.get_center().y
			if not photo(q.icon,Rect2(r.position.x+4,r.position.y+3,44,STEP-8)): command(q.icon,Vector2(r.position.x+26,y),32,0.,false,Look.own().lightened(.3))
			var w=say(q.text,r.position.x+54,y,14,Look.ENERGY if q.get("urgent",false) else Look.TXT,700)
			if q.count>1: say(str(q.count),r.position.x+54+w+8,y,14,Look.DIM,800)
			zone(r,id,q.title,"",func(_e): hud.care_for(q),false,"",q.more)

# ---------- left: only the groups that have somebody ----------
class Groups extends Pane:
	const STEP=42.
	func _init(): rises=Vector2(-14,0)
	func shown()->bool: return data!=null and data.size()>0
	func measure():
		units=Vector2(116,data.size()*STEP+8)
		plain()
	func paint():
		plate()
		var list=data.duplicate()
		list.sort_custom(func(a,b): return (a.n+9)%10<(b.n+9)%10)
		for i in list.size():
			var g=list[i]
			var id="group:%d"%g.n
			var r=Rect2(5,5+i*STEP,106,STEP-2)
			if i and not g.get("selected",false): line(Vector2(18,r.position.y-1),Vector2(98,r.position.y-1),Look.HAIR)
			if g.get("selected",false) or hot==id: r=button_face(r,CARD,id,g.get("selected",false),false)
			else:
				soft(id+"over",0.)
				soft(id+"on",0.)
			var y=r.get_center().y
			say(str(g.n),r.position.x+13,y,14,Look.TXT if g.get("selected",false) else Look.DIM,800,.5)
			var name:String=g.get("icon","army")
			if not photo(name,Rect2(r.position.x+22,r.position.y+3,50,STEP-8)): command(name,Vector2(r.position.x+47,y),32)
			num(str(g.count),r.end.x-9,y,17,Look.TXT,800,1.)
			zone(r,id,"Группа %d: %s, %d"%[g.n,g.name,g.count],str(g.n),func(e): hud.group(g.n,e.ctrl_pressed,e.shift_pressed),false,"","Дважды — показать. Ctrl+%d назначит заново, Shift+%d добавит"%[g.n,g.n])

# ---------- one short line on a plate ----------
# data: {icon,text,colour,key,act,title}
class Chip extends Pane:
	func face_of(): return data.get("face",data.text)      # a countdown keeps its face, or it would come up anew every second
	func measure():
		var w=16.+(48. if data.has("photo") else 34.)+width(data.text,15,data.get("weight",700))+20.
		if data.get("key",""): w+=14.+width(data.key,12,700)
		units=Vector2(w,data.get("tall",40.))
		outline=rounded(Rect2(Vector2.ZERO,units),minf(PLATE,units.y*.5))
	func accent()->Color: return data.get("tint",data.get("colour",Look.own()))
	func paint():
		plate(.35,.55 if data.has("tint") else .2,minf(PLATE,units.y*.5))
		var over=soft("over",1. if hot else 0.,.14)
		if over>0. and data.has("act"): sheet(Rect2(Vector2(3,3),units-Vector2(6,6)),units.y*.5-3,Color(1,1,1,.12*over),Color(1,1,1,.05*over))
		var c:Color=data.get("colour",Look.TXT)
		var y=units.y*.5
		var x=50.
		if data.has("photo"):
			photo(data.photo[0],Rect2(12,3,44,units.y-6))
			x=62.
		else: command(data.icon,Vector2(29,y),32,0.,false,data.get("tint",c))
		x+=say(data.text,x,y,15,c,data.get("weight",700))
		if data.get("key",""): say(data.key,x+14,y,12,Look.DIM,700)
		if data.has("act"): zone(Rect2(Vector2.ZERO,units),"chip",data.get("title",""),data.get("key",""),data.act)

# ---------- the explanation of what the mouse is on ----------
# data: {title,key,about,cost:[[art,value,lacking]],rows:[[colour or null,what,number,note]],lines:[[text,colour]]}
class Tip extends Pane:
	const ROW=21.
	func measure():
		var w=width(data.title,16,700)
		if data.key: w+=16+key_room()
		var h=38.
		if data.get("about",""):
			w=maxf(w,width(data.about,14,500))
			h+=ROW
		for q in data.lines:
			w=maxf(w,width(q[0],14,700 if q[1]==Look.ENERGY else 500))
			h+=ROW
		var c=0.
		for q in data.get("cost",[]): c+=26+width(q[1],16,800)+14
		if c>0.: h+=28.
		var rows=data.get("rows",[])
		if rows:
			h+=rows.size()*ROW+6
			w=maxf(w,number_at()-16+rows.reduce(func(a,q): return maxf(a,width(q[3],13,500)+(10. if q[3] else 0.)),0.))
		units=Vector2(maxf(w,c-14)+32,h+4)
		outline=rounded(Rect2(Vector2.ZERO,units),CARD)
		rises=Vector2(0,5)
	func key_room()->float: return key_width(data.key,13,800)+14
	func names_at()->float: return 32. if data.rows.any(func(q): return q[0]!=null) else 16.
	# the numbers of the rows stand in one column, this is its right end
	func number_at()->float: return names_at()+data.rows.reduce(func(a,q): return maxf(a,width(q[1],14,500)),0.)+16+data.rows.reduce(func(a,q): return maxf(a,digit(14,700)*q[2].length()),0.)
	func face_of(): return data.title
	func paint():
		plate(.75,.25,CARD)
		say(data.title,16,20,16,Look.TXT,700)
		if data.key:
			var r=Rect2(units.x-12-key_room(),9,key_room(),22)
			sheet(r,7,Color(1,1,1,.18),Color(1,1,1,.07))
			rim(r,7,Color(1,1,1,.40),Color(1,1,1,.14))
			key_name(data.key,r.get_center().x,20,13,Look.TXT,800,.5)
		var y=44.
		if data.get("about",""):
			say(data.about,16,y,14,Look.DIM)
			y+=ROW
		if data.get("cost",[]):
			var x=16.
			y+=3
			for q in data.cost:
				if q[0]=="clock": icon("clock",Vector2(x+9,y),18,Look.DIM)
				else: art(q[0],Vector2(x+10,y),22)
				x+=26
				x+=say(q[1],x,y,16,Look.ENERGY if q[2] else Look.TXT,800)+14
			y+=25
		if data.get("rows",[]):
			var name_=names_at()
			var end=number_at()
			for q in data.rows:
				if q[0]!=null: sheet(Rect2(16,y-5,9,10),3,q[0].lightened(.15),q[0].darkened(.05))
				say(q[1],name_,y,14,Look.DIM)
				num(q[2],end,y,14,Look.TXT,700,1.)
				say(q[3],end+10,y,13,Look.DIM)
				y+=ROW
			y+=6
		for q in data.lines:
			say(q[0],16,y,14,q[1],700 if q[1]==Look.ENERGY else 500)
			y+=ROW
	func _has_point(_p)->bool: return false
