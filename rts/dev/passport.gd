extends "res://rts/ui/pane.gd"
# The passport of the thing under the cursor: what it is, whose, how it is and what it is busy with. It stands beside
# the thing and takes no click. Of a foreign thing in a match not yet spoiled only what everybody sees is told.
const Names=preload("res://rts/names.gd")
const Economy=preload("res://rts/economy.gd")
const Mind=preload("res://rts/dev/mind.gd")
const Plate_=preload("res://rts/ui/pane.gd")
const WIDE=320.
const ORDERS={"idle":"стоит","move":"едет","attack_move":"идёт с боем","attack":"атакует","patrol":"патрулирует","hold":"держит позицию","build":"идёт строить","gather":"добывает","return_cargo":"везёт груз"}
const DIGGER={"idle":"без дела","wait":"ждёт своей очереди","to ore":"едет к руде","face":"встаёт к руде","dig":"копает","home":"везёт груз на переработку","turn":"разворачивается к приёмнику","line":"встаёт на разгрузку","dump":"разгружается","leave":"отъезжает","flee":"уходит из-под огня"}
var dev
var on=false
var motion=false
var unit=null                    # whose passport is shown
var rows=[]                      # its lines, the first is the name
var read_ms=0

func _ready():
	hud=self
	super._ready()
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	visible=false
func k()->float:
	var s=get_viewport_rect().size
	return minf(s.y/1080.,s.x/1500.)
func moving()->bool: return false
func passing()->bool: return false
func tip(_pane,_zone): pass

# The thing under a point of the screen; nothing under a plate of the interface.
func thing(at:Vector2):
	if at.x<0.: return null
	var over=get_viewport().gui_get_hovered_control()
	while over!=null:
		if over is Plate_: return null
		over=over.get_parent() as Control
	return dev.session.controls.pick.at(at,dev.session.selection.team)

# Every frame: the tank drives, and its passport with it. The words are read five times a second.
func follow_pointer():
	var u=null
	var at=Vector2.INF
	if on and dev.playing():
		at=dev.session.controls.seen
		u=thing(at)
	if u==null:
		unit=null
		visible=false
		return
	var now=Time.get_ticks_msec()
	if u!=unit or now-read_ms>=200:
		var fresh=read(u)
		if u!=unit or fresh!=rows:
			rows=fresh
			queue_redraw()
		unit=u
		read_ms=now
	visible=true
	stand(dev.session.controls.pick.rect(u),at)

func stand(r:Rect2,at:Vector2):
	var screen=get_viewport_rect().size
	units=Vector2(WIDE,height())
	var wide=(units*k()).ceil()
	var x=maxf(r.end.x,at.x+18.*k())+12.*k()
	var y=clampf(at.y-wide.y*.3,8.,screen.y-wide.y-8.)
	# the window of the developer lies over the passport: at it, the passport goes to the other side of the thing too
	var taken:bool=dev.panel.visible and Rect2(dev.panel.position,dev.panel.size).intersects(Rect2(x,y,wide.x,wide.y))
	if taken or x+wide.x>screen.x-8.: x=minf(r.position.x,at.x-18.*k())-12.*k()-wide.x
	var spot=Vector2(clampf(x,8.,screen.x-wide.x-8.),y).round()
	if position!=spot or size!=wide:
		position=spot
		home=spot
		size=wide
		queue_redraw()

func height()->float:
	var h=16.
	for i in rows.size(): h+=(20. if i==0 else 18.)*laid(rows[i],WIDE-28,16 if i==0 else 14,3).size()
	return h

func paint():
	if rows.is_empty(): return
	units=Vector2(WIDE,height())
	plain()
	plate(.35,.1)
	var y=8.
	for i in rows.size():
		var step=20. if i==0 else 18.
		for words in laid(rows[i],WIDE-28,16 if i==0 else 14,3):
			say(words,14,y+step*.5,16 if i==0 else 14,Look.TXT,800 if i==0 else 500,0.,WIDE-24)
			y+=step

# ---------- what it says ----------
func known(u)->bool:
	var sim=dev.session.sim
	return dev.observer or dev.shell.cheated or not sim.hostile(dev.session.selection.team,u.team)

# A tank has its levels in its name already.
func level(u)->String:
	var sim=dev.session.sim
	if u.kind=="turret": return "уровень %d"%int(u.job.get("level",1))
	if u.kind=="hq": return "уровень T%d"%sim.purses[u.team].tier
	if u.building(): return "уровень T%d"%Economy.building_tier(sim.econ,u.kind)
	return ""

func read(u)->Array:
	var sim=dev.session.sim
	var owner=Look.TITLES[sim.sides[u.team].faction]+(" (твои)" if u.team==dev.session.selection.team and not dev.observer else "")
	var lv=level(u)
	var out=[dev.session.ui.name_of(u),owner+("  ·  "+lv if lv else ""),"Прочность: %d из %d"%[ceili(u.hp()),ceili(u.max_hp())]]
	if not known(u): return out
	if u.combat(): tank(u,out)
	elif u.building(): house(u,out)
	else: worker(u,out)
	return out

func tank(u,out:Array):
	var t=u.body
	var doing:String=ORDERS.get(u.order.type,"занят")
	var foe=u.order.get("target")
	if u.order.type=="attack" and foe!=null and foe.alive: doing+=": "+dev.session.ui.name_of(foe)
	out.append("Сейчас: "+doing)
	out.append("Скорость: до %s м/с"%("%.1f"%u.m.top).replace(".",","))
	var wait:float=t.time_to_ready()
	var next="готов" if wait<.05 else "через %s с"%("%.1f"%wait).replace(".",",")
	if t.turret_type in ["smoky","railgun","thunder"]: out.append("Перезарядка %s с  ·  выстрел %s"%[("%.1f"%(t.gun.reload*.001)).replace(".",","),next])
	else: out.append("Боезапас: %d %%  ·  огонь %s"%[int(t.ammo()*100.),next])

func worker(u,out:Array):
	var sim=dev.session.sim
	if u.kind=="harvester":
		out.append("Сейчас: "+DIGGER.get(u.job.get("state","idle"),"занят"))
		out.append("Груз: %d из %d"%[int(u.job.load),int(sim.works.harvest.capacity(u))])
		return
	var o=u.order
	if o.type=="build":
		var house=o.get("target")
		var what:String=house.kind if house!=null else str(o.get("what",""))     # a site left unfinished: "what" may be empty
		if house!=null and house.alive and house.progress<1. and u.job.get("state")=="build": out.append("Сейчас: строит — %s, %d %%"%[Mind.building(what),int(house.progress*100.)])
		else: out.append("Сейчас: идёт строить — %s"%Mind.building(what))
	else: out.append("Сейчас: "+ORDERS.get(o.type,"занят"))

func house(u,out:Array):
	var sim=dev.session.sim
	var purse=sim.purses[u.team]
	var mine=sim.units_of(u.team)
	if u.progress<1.:
		out.append("Строится: %d %%  ·  строителей %d"%[int(u.progress*100.),mine.filter(func(v): return v.kind=="builder" and v.order.get("target")==u).size()])
		return
	var queue:Array=u.job.get("queue",[])
	if u.kind=="factory":
		if queue.is_empty(): out.append("Ничего не собирает")
		else:
			var item=queue[0]
			var what=Mind.kit(item.hull,item.gun) if item.has("hull") else Mind.building(item.kind)
			out.append("Собирает: %s, %d %%%s"%[what,int(sim.works.produce.progress(u)*100.),"  ·  ещё %d"%(queue.size()-1) if queue.size()>1 else ""])
	elif u.kind=="laboratory":
		if queue.is_empty(): out.append("Ничего не изучает")
		else: out.append("Изучает: %s, %d %%"%[Mind.study_name(sim,queue[0].study),int((1.-queue[0].left/queue[0].time)*100.)])
	elif u.kind=="hq" and sim.works.research[u.team]!=null:
		var r=sim.works.research[u.team]
		out.append("Изучает T%d: %d %%"%[r.tier,int((1.-r.left/r.time)*100.)])
	elif u.kind=="separator":
		out.append("Перерабатывает" if u.body.working else "Стоит без сырья или энергии")
		var docked=mine.filter(func(v): return v.kind=="harvester" and v.job.get("dock")==u).size()
		out.append("Сборщиков приписано: %d"%docked)
	var takes:int=purse.energy_of(u.kind)
	if takes>0: out.append("Берёт энергии: %d"%takes)
	if purse.deficit(): out.append("Не хватает энергии: занято %d из %d"%[purse.used(),purse.supply()])
	elif u.kind in ["hq","powerplant"]: out.append("Энергия стороны: занято %d из %d"%[purse.used(),purse.supply()])
