extends RefCounted
# Сторож странностей (бриф 455): в любой партии сам замечает, что случилось невозможное или бессмысленное. «Часть» матча
# (step(dt)). ОН ТОЛЬКО ЧИТАЕТ: без случайных чисел, приказов и изменений правил, партия с ним и без него одна и та же.
# Включить в любой партии: RTS_HUNT=1 (строки в вывод) или RTS_HUNT=путь_к_файлу (ещё и в файл). В проверках: attach(sim).
# Строка тревоги: «  HUNT правило | сторона | №id что | с мм:сс по мм:сс (N с) | подробности»; в конце HUNTSTAT и HUNTSUM.
const Names=preload("res://rts/names.gd")
const Economy=preload("res://rts/economy.gd")
const LOOK:=.5
const STREAMS:=["flamethrower","freeze","isida"]
const SILENT_S:=6.        # танк молчит по врагу, которого видит и может достать
const STUCK_S:=12.        # есть приказ ехать, а не едет
const MILL_S:=30.         # толчётся на месте
const HARVEST_S:=30.      # сборщик стоит при живой руде и без угрозы
const SITE_S:=45.         # стройка не растёт
const QUEUE_S:=30.        # очередь не движется (фабрика «exit» до 20 с законно)
const EMPTY_S:=90.        # заводы пустые при деньгах и энергии
const PLACE_S:=3.         # машина вне карты, под землёй или в доме
const BACK_S:=15.          # приказ туда-обратно: столько возвратов к прежнему приказу за это время
const BACK_N:=4
const MOST_LINES:=6       # примеров каждого правила в выводе

var sim
var file_:=""
var alarms:=[]            # {rule, team, id, who, from, till, detail}
var tally:={}             # правило -> сколько
var timers:={}            # ключ -> [накоплено, перерыв, тревога или null]
var due:=0.
var reported:=false
var last_fire:={}         # id -> секунда последнего выстрела или струи
var shots_seen:={}        # id -> c.shots
var hurt_now:={}          # id стрелка -> нанесено за этот шаг
var guns:={}              # "gun M" -> меры
var mods_seen:={}         # id -> [корпус, пушка]
var spot_:={}             # id -> [точка, секунда, путь, прошлая точка]
var queues:={}            # id заказа -> {team, what, cost, house}
var plans_:={}            # id плана -> {team, cost}
var refunded:=[]
var elements_:=[]
var income_:=[]
var new_units:=[]
var was_at:={}            # id -> место на прошлом взгляде
var pace:={}              # id -> скорость по пройденному, м/с (m.v у машины не всегда то, что с ней было)
var swings:={}            # id -> {was: прежний приказ, now: нынешний, back: секунды возвратов, said}

static func from_env(match_):
	var want:=OS.get_environment("RTS_HUNT")
	if want=="" or match_.mode=="bare": return null
	return attach(match_,want if want!="1" else "")

static func attach(match_,to:=""):
	var h=new()
	h.begin(match_,to)
	match_.parts.append(h)
	match_.set_meta("hunt",h)
	return h

func begin(match_,to:String):
	sim=match_
	file_=to
	for team in sim.sides.size():
		refunded.append(0.)
		elements_.append(0.)
		income_.append(0.)
	sim.wounded.connect(wounded)
	sim.unit_added.connect(func(u): new_units.append(u))
	sim.over.connect(func(_w): report())
	if sim.objects: sim.objects.taken.connect(taken)

# ---------- тревоги ----------
func clock_(t:float)->String: return "%d:%02d"%[int(t)/60,int(t)%60]
func who_(u)->String:
	if u==null: return ""
	if u.kind=="tank": return "%s+%s M%d/%d"%[u.body.hull_type,u.body.turret_type,u.body.hull_mod,u.body.turret_mod]
	return u.kind

func raise(rule:String,team:int,id:int,who:String,detail:String,from:=-1.):
	var a={"rule":rule,"team":team,"id":id,"who":who,"from":sim.clock if from<0. else from,"till":sim.clock,"detail":detail}
	alarms.append(a)
	tally[rule]=tally.get(rule,0)+1
	return a

# Условие, которое должно держаться `need` секунд. Перерыв короче двух секунд не сбрасывает счёт.
func hold(rule:String,key,bad:bool,span:float,need:float,u,detail:Callable,team:=-1,id:=-1,who:=""):
	var k=[rule,key]
	var q=timers.get(k)
	if not bad:
		if q==null: return
		q[1]+=span
		if q[1]>=2.: timers.erase(k)
		return
	if q==null:
		q=[0.,0.,null,sim.clock]
		timers[k]=q
	q[0]+=span
	q[1]=0.
	if q[2]!=null:
		q[2].till=sim.clock
		return
	if q[0]<need: return
	q[2]=raise(rule,u.team if u!=null else team,u.id if u!=null else id,who_(u) if u!=null else who,detail.call(),q[3])

# ---------- по шагам ----------
func step(dt:float):
	if reported: return
	fire(dt)
	watch_queues()
	due-=dt
	if due>0.:
		new_units.clear()
		return
	due+=LOOK
	var live:={}
	for u in sim.units.values():
		if not u.alive or u.m==null: continue
		pace[u.id]=u.m.p.distance_to(was_at.get(u.id,u.m.p))/LOOK
		was_at[u.id]=u.m.p
	for u in sim.units.values():
		if not u.alive or sim.out(u.team): continue
		live[u.id]=u
		if u.m!=null: place(u)
		if u.kind=="tank": tank(u)
		elif u.kind=="harvester": harvester(u)
		elif u.building(): house(u)
	for team in sim.sides.size():
		if not sim.out(team): side(team)
	ending()
	forget(live)
	new_units.clear()
	for team in sim.sides.size():
		elements_[team]=sim.purses[team].elements
		income_[team]=sim.purses[team].income

# Что пропало из списка юнитов, перестаём считать.
func forget(live:Dictionary):
	for k in timers.keys():
		if k[1] is int and k[0] in ["silent","silent_march","stuck","milling","idle_harvester","site","queue","off_map","in_house","under_ground","perk_not_worn"] and not live.has(k[1]): timers.erase(k)

# ---------- стрельба ----------
func wounded(victim,by,taken:float,_left:float):
	if victim==null or by==null or not is_instance_valid(by.tank): return
	var from=sim.unit_of(by.tank)
	if from==null: return
	hurt_now[from.id]=hurt_now.get(from.id,0.)+taken
	# свой по своему: не должно быть никогда (сплэш своих обходит, кроме себя)
	if not sim.hostile(by.team,victim.team) and victim!=from and taken>.01:
		hold("friendly_fire",from.id,true,LOOK,0.,from,func(): return "задел своего №%d %s на %.1f"%[victim.id,who_(victim),taken])

func gun_row(t)->Dictionary:
	var k:="%s M%d"%[t.turret_type,t.turret_mod]
	if not guns.has(k): guns[k]={"gun":t.turret_type,"shots":0,"dealt":0.,"nominal":0.,"firing":0.,"still_seen":0.,"still_fired":0.,"go_seen":0.,"go_fired":0.,"wall":0,"flat":0,"flat_miss":0}
	return guns[k]

# Каждый шаг: счётчики экипажей (выстрелы), струи, и что сделал выстрел.
func fire(dt:float):
	var now:float=sim.clock
	for c in sim.fight.crews:
		var u=sim.unit_of(c.tank)
		if u==null: continue
		var t=c.tank
		if u.alive: swing(u)
		var before=shots_seen.get(u.id)
		shots_seen[u.id]=c.shots
		var dealt:float=hurt_now.get(u.id,0.)
		if t.turret_type in STREAMS:
			var jet:=gun_row(t)
			if c.firing:
				last_fire[u.id]=now
				jet.firing+=dt
			jet.dealt+=dealt
			continue
		var q=gun_row(t)
		q.dealt+=dealt
		if before==null or c.shots==before: continue
		last_fire[u.id]=now
		var n:int=c.shots-before
		q.shots+=n
		q.nominal+=t.damage*n
		# выстрел в стену: на цели «чисто», а линии нет
		if c.foe!=null and c.foe.alive and c.clear and t.turret_type!="ricochet" and sim.field.blocked(sim.fight.eye(t),sim.fight.body(c.foe)).is_finite():
			q.wall+=n
		# по стоящей цели мгновенная пушка (без снаряда в полёте) не должна мазать
		if not t.stats.has("projectile_speed") and c.foe!=null and c.foe.alive and c.clear:
			var e=sim.unit_of(c.foe)
			if e!=null and e.m!=null and e.m.v.length()<.3 and t.turret_type in ["smoky","railgun","thunder","shotgun","vulcan"]:
				q.flat+=1
				if dealt<=0.: q.flat_miss+=1
	hurt_now.clear()

# Приказ туда-обратно: два куска логики спорят за одну машину (каждый шаг: споры идут чаще, чем раз в полсекунды).
func swing(u):
	var o=u.order
	var sig:String=o.type
	if o.get("target")!=null and "id" in o.target: sig+=" №%d"%o.target.id
	elif o.get("point")!=null: sig+=" "+str(o.get("click",o.point).round())
	var q=swings.get(u.id)
	if q==null:
		swings[u.id]={"was":"","now":sig,"back":[],"said":-1e9}
		return
	if sig==q.now: return
	var back:bool=sig==q.was
	q.was=q.now
	q.now=sig
	if not back: return
	q.back.append(sim.clock)
	while sim.clock-q.back[0]>BACK_S: q.back.pop_front()
	if q.back.size()>=BACK_N and sim.clock-q.said>=60.:
		q.said=sim.clock
		raise("order_flapping",u.team,u.id,who_(u),"приказ %d раза за %.0f с вернулся к прежнему: «%s» ↔ «%s», место %s"%[q.back.size(),sim.clock-q.back[0],q.was,q.now,str(u.m.p.round())],q.back[0])

func cycle(t)->float:
	var s:float=float(t.gun.get("reload",0))*.001+float(t.gun.get("chargingTimeMsec",0))*.001
	match t.turret_type:
		"shotgun": s=maxf(s,float(t.stats.charge))
		"ricochet": s=maxf(s,float(t.stats.energy_per_shot)/maxf(1.,float(t.stats.energy_recharge)))
		"vulcan": s=float(t.stats.spinup)
		"flamethrower","freeze","isida": s=1.
	return s

# Враг, по которому этот танк мог бы стрелять прямо сейчас: виден его стороне, в дальности, линия чистая.
func target_of(u):
	var t=u.body
	var eye:Vector3=sim.fight.eye(t)
	var best=null
	var far:float=t.weapon_range*.95
	var limit:float=deg_to_rad(sim.fight.cfg.elevation)
	for e in sim.units.values():
		if e.kind!="tank" or not e.alive or not sim.hostile(u.team,e.team) or sim.out(e.team) or not e.body.alive: continue
		var d:float=u.m.p.distance_to(e.m.p)
		if d>far: continue
		# из низины верхнего этажа не видно без своих наверху: такую пару не считаем вовсе
		var y:float=e.body.position.y
		if y>=3.8 and t.position.y<sim.fight.floor_line(y): continue
		if not sim.visible_to(u.team,e): continue
		var end:Vector3=sim.fight.body(e.body)
		if absf(atan2(end.y-eye.y,maxf(.1,d)))>limit: continue
		if sim.field.blocked(eye,end).is_finite(): continue
		best=e
		far=d
	return best

func tank(u):
	var t=u.body
	var c=u.c
	if c==null or not t.alive: return
	var m:=[t.hull_mod,t.turret_mod]
	var was=mods_seen.get(u.id)
	mods_seen[u.id]=m
	if was==null: arrived_tank(u)
	elif m[0]>was[0] or m[1]>was[1]:
		var top:int=sim.works.top_of(u)
		var part:="корпус" if m[0]>was[0] else "пушка"
		if maxi(m[0] if m[0]>was[0] else 0,m[1] if m[1]>was[1] else 0)>top:
			raise("rule_mod_closed",u.team,u.id,who_(u),"%s стала M%d/%d при открытом не выше M%d"%[part,m[0],m[1],top])
	perks(u)
	var busy:bool=t.down or u.m.pinned or u.job.get("paid_install")!=null or c.state in ["withdraw","reload"] or c.friend!=null \
		or (t.turret_type in STREAMS and t.empty_lock) or (t.turret_type=="vulcan" and c.pause) or t.turret_type=="isida"
	var e=null if busy else target_of(u)
	if e!=null:
		var moving:bool=pace.get(e.id,0.)>1.5
		var q=gun_row(t)
		var fired:bool=sim.clock-float(last_fire.get(u.id,-1e9))<=cycle(t)+1.
		q["go_seen" if moving else "still_seen"]+=LOOK
		if fired: q["go_fired" if moving else "still_fired"]+=LOOK
		# струи с конусом на марше молчат по замыслу: игрок сказал ехать (auto/fight.gd)
		var march:bool=t.stats.has("cone_angle") and not c.manual and not c.hold and not c.committed and not c.stuck
		var silent:bool=sim.clock-float(last_fire.get(u.id,-1e9))>cycle(t)+2.
		hold("silent_march" if march else "silent",u.id,silent,LOOK,SILENT_S,u,why.bind(u,e))
	else: for rule in ["silent","silent_march"]: hold(rule,u.id,false,LOOK,SILENT_S,u,Callable())

func why(u,e)->String:
	var t=u.body
	var c=u.c
	var fwd:Vector3=t.barrel_forward()
	var to:Vector3=sim.fight.body(e.body)-t.position
	var off:=rad_to_deg(absf(Vector2(fwd.x,fwd.z).angle_to(Vector2(to.x,to.z))))
	return "враг №%d %s в %.1f м из %.1f, едет %.1f м/с; ствол мимо на %.0f°; приказ %s, цель экипажа %s, чисто %s, состояние %s, перезарядка %.1f с, заряд %.1f, боезапас %.0f%%, тепло %.1f, ждёт жары %s, место %s"%[
		e.id,who_(e),u.m.p.distance_to(e.m.p),t.weapon_range,pace.get(e.id,0.),off,u.order.type,
		("нет" if c.foe==null else "№%d"%(sim.unit_of(c.foe).id if sim.unit_of(c.foe)!=null else -1)),str(c.clear),c.state,t.cooldown,t.charge,t.ammo()*100.,t.heat,str(c.pause),str(u.m.p.round())]

func arrived_tank(u):
	var t=u.body
	var need:int=sim.purses[u.team].tank_tier(t.hull_type,t.turret_type)
	if need>sim.purses[u.team].tier and sim.clock>1.:
		raise("rule_tier",u.team,u.id,who_(u),"танк уровня T%d у стороны на T%d"%[need,sim.purses[u.team].tier])

func perks(u):
	var p=sim.works.tech.perks
	if not p.on(): return
	var c=u.c
	var t=u.body
	var bad:bool=c.gun_half!=p.half(u.team,t.turret_type) or c.hull_half!=p.half(u.team,t.hull_type)
	hold("perk_not_worn",u.id,bad,LOOK,2.,u,func(): return "изучено: пушка «%s», корпус «%s»; на танке: «%s», «%s»"%[p.half(u.team,t.turret_type),p.half(u.team,t.hull_type),c.gun_half,c.hull_half])

# ---------- движение и место ----------
func fighting(u)->bool: return u.c!=null and (u.c.firing or (u.c.foe!=null and u.c.clear and u.m.p.distance_to(Vector2(u.c.foe.position.x,u.c.foe.position.z))<u.body.weapon_range*1.15))

func place(u):
	var m=u.m
	var p:Vector2=m.p
	var f=sim.field
	var outside:bool=p.x<f.ox or p.y<f.oz or p.x>f.ox+f.gx*.5 or p.y>f.oz+f.gz*.5
	hold("off_map",u.id,outside,LOOK,PLACE_S,u,func(): return "за краем карты %s"%str(p.round()))
	var body:Node3D=u.body
	var ground:float=sim.stage.map.height_at(p)
	var under:bool=body.position.y<ground-2.
	hold("under_ground",u.id,under,LOOK,PLACE_S,u,func(): return "высота %.1f при земле %.1f в %s"%[body.position.y,ground,str(p.round())])
	var inside=null
	var state:String=str(u.job.get("state",""))
	if not m.pinned and not (u.kind=="harvester" and state in ["turn","line","dump","leave"]) and not (u.kind=="builder" and state in ["back","build","leave"]):
		for b in sim.units.values():
			if b.m!=null or not b.alive: continue
			if absf(p.x-b.at.x)<b.half-.8 and absf(p.y-b.at.y)<b.half-.8:
				inside=b
				break
	hold("in_house",u.id,inside!=null,LOOK,PLACE_S,u,func(): return "внутри %s №%d (сторона %d) в %s, приказ %s"%[inside.kind,inside.id,inside.team,str(p.round()),u.order.type])
	# приказ есть, а машина не едет
	var going:bool=not m.arrived and not m.pinned and u.order.type in ["move","attack_move","patrol","attack","gather","return_cargo","build"]
	if u.kind=="harvester" and state in ["dig","dump","turn","line","leave","face","wait","flee"]: going=false
	if u.kind=="builder" and state in ["turn","back","build"]: going=false
	if u.kind=="tank" and (u.body.down or fighting(u)): going=false
	var s=spot_.get(u.id)
	if s==null or not going:
		s={"at":p,"since":sim.clock,"path":0.,"last":p,"far":p,"farsince":sim.clock,"farpath":0.}
		spot_[u.id]=s
	var moved:float=p.distance_to(s.last)
	s.path+=moved
	s.farpath+=moved
	s.last=p
	if p.distance_to(s.at)>1.5:
		s.at=p
		s.since=sim.clock
	if p.distance_to(s.far)>6.:
		s.far=p
		s.farsince=sim.clock
		s.farpath=0.
	var still:bool=going and sim.clock-s.since>=1.
	var detail:=func(): return "приказ %s, цель езды %s (%.0f м), место %s, why «%s», wait %.1f, соседей %d, path %d"%[u.order.type,str(m.goal.round()),p.distance_to(m.goal),str(p.round()),m.why,m.wait,m.near.size(),m.path.size()]
	hold("stuck",u.id,still,LOOK,STUCK_S,u,detail)
	var mill:bool=going and sim.clock-s.farsince>=10. and s.farpath>18.
	hold("milling",u.id,mill,LOOK,MILL_S-10.,u,detail)

# ---------- рабочие ----------
func ore_alive()->bool:
	return sim.works.deposits.list.any(func(d): return not d.dead and (d.endless or d.left>=1.))

func harvester(u):
	var j=u.job
	var type:String=u.order.type
	var standing:bool=u.m.v.length()<.2 and (str(j.get("state","")) in ["idle","wait"] or not type in ["gather","return_cargo"]) and str(j.get("state",""))!="flee"
	if standing:
		for e in sim.units.values():
			if e.alive and e.kind=="tank" and sim.hostile(u.team,e.team) and e.m.p.distance_to(u.m.p)<30.:
				standing=false
				break
	if standing and not ore_alive(): standing=false
	var detail:=func():
		var near=null
		var base:=INF
		for d in sim.works.deposits.list:
			if not d.dead and (d.endless or d.left>=1.) and (near==null or d.at.distance_to(u.m.p)<near.at.distance_to(u.m.p)): near=d
		for b in sim.units.values():
			if b.alive and b.team==u.team and b.kind in ["hq","outpost"] and near!=null: base=minf(base,b.at.distance_to(near.at))
		return "приказ %s, состояние %s, auto %s, груз %.0f, ближняя живая руда %.0f м (от неё до своей базы %.0f м), место %s"%[type,j.get("state",""),str(j.get("auto")),j.get("load",0.),near.at.distance_to(u.m.p) if near else -1.,base if base<INF else -1.,str(u.m.p.round())]
	hold("idle_harvester",u.id,standing,LOOK,HARVEST_S,u,detail)

# ---------- дома ----------
func house(u):
	if u.progress<1.:
		var k=["site_progress",u.id]
		var q=timers.get(k)
		if q==null or q[0]!=u.progress: timers[k]=[u.progress,sim.clock]
		var since:float=timers[k][1]
		var lag:=func():
			var men:Array=sim.units_of(u.team).filter(func(v): return v.kind=="builder")
			var said:=men.map(func(v): return "№%d %s/%s цель %s"%[v.id,v.order.type,v.job.get("state",""),str(v.order.target.id) if v.order.get("target")!=null and "id" in v.order.target else "-"])
			return "стройка на %.0f%%, строителей %d: %s"%[u.progress*100.,men.size(),str(said)]
		hold("site",u.id,sim.clock-since>=2.,LOOK,SITE_S,u,lag)
		return
	var queue:Array=u.job.get("queue",[])
	if queue.is_empty():
		timers.erase(["queue_sig",u.id])
		hold("queue",u.id,false,LOOK,QUEUE_S,u,Callable())
		return
	var head:Dictionary=queue[0]
	var sig:=str([head.get("id"),head.get("left"),u.job.get("phase"),u.job.get("left")])
	var k=["queue_sig",u.id]
	var q=timers.get(k)
	if q==null or q[0]!=sig: timers[k]=[sig,sim.clock]
	var paused:bool=sim.purses[u.team].deficit() or sim.works.tech.refitting(u)
	hold("queue",u.id,not paused and sim.clock-timers[k][1]>=1.,LOOK,QUEUE_S,u,func(): return "очередь %d, первый %s, фаза %s"%[queue.size(),str(head.get("study",head.get("kind",str(head.get("hull"))+"+"+str(head.get("gun"))))),u.job.get("phase")])

# ---------- сторона ----------
func side(team:int):
	var p=sim.purses[team]
	var gap:float=p.minerals-p.balance()
	hold("money_gap",team,absf(gap)>.5,LOOK,0.,null,func(): return "в кошельке %.1f, а по книгам %.1f (разница %.1f)"%[p.minerals,p.balance(),gap],team,0,"кошелёк")
	hold("money_negative",team,p.minerals<-.01 or p.elements<-.01,LOOK,0.,null,func(): return "минералы %.1f, элементы %.1f"%[p.minerals,p.elements],team,0,"кошелёк")
	var raw:float=sim.works.raw_balance(team)
	hold("raw_gap",team,absf(raw)>2.,LOOK,2.,null,func(): return "сырьё не сходится на %.1f"%raw,team,0,"сырьё")
	# энергия: за ключом брони должен кто-то стоять
	var lost_:=[]
	var queued:={}
	for u in sim.units.values():
		if u.team==team and u.building():
			for q in u.job.get("queue",[]): queued["q%d"%q.id]=true
	var plans:={}
	for q in sim.works.build.plans: plans["s%d"%q.id]=true
	for key in p.reserved:
		var id:=int(str(key).substr(1))
		var ok_:=true
		match str(key)[0]:
			"u": ok_=sim.units.has(id)
			"q": ok_=queued.has(key)
			"s": ok_=plans.has(key)
		if not ok_: lost_.append(key)
	hold("energy_leak",team,not lost_.is_empty(),LOOK,2.,null,func(): return "энергия занята за тем, чего нет: %s"%str(lost_.slice(0,5)),team,0,"энергия")
	var plants:int=sim.works.finished(team,"powerplant").size()
	hold("effect_after_house",team,plants!=p.plants,LOOK,2.,null,func(): return "электростанций стоит %d, а энергия считается за %d"%[plants,p.plants],team,0,"энергия")
	var shops:int=sim.works.finished(team,"workshop").size()
	hold("effect_after_house",team*10+1,shops!=sim.works.late.masters[team],LOOK,2.,null,func(): return "цехов стоит %d, а счётчик цеха %d"%[shops,sim.works.late.masters[team]],team,0,"цех")
	var dead:bool=sim.bases[team]==null or not sim.bases[team].alive
	hold("effect_after_house",team*10+2,dead and p.hq>0,LOOK,2.,null,func(): return "штаба нет, а энергия штаба считается",team,0,"штаб")
	empty_factories(team)

func empty_factories(team:int):
	var p=sim.purses[team]
	var shops:Array=sim.works.finished(team,"factory")
	var idle:Array=shops.filter(func(b): return b.job.queue.is_empty() and not sim.works.tech.refitting(b))
	var bad:bool=not idle.is_empty() and p.minerals>=250. and p.spare()>=p.energy_of("hunter") and not p.deficit()
	hold("factories_empty",team,bad,LOOK,EMPTY_S,null,func(): return "заводов %d, пустых %d, минералы %d, энергия %d/%d"%[shops.size(),idle.size(),int(p.minerals),p.used(),p.supply()],team,0,"заводы")

# ---------- оплачено, а результата нет ----------
func watch_queues():
	var now_q:={}
	var houses:={}
	for u in sim.units.values():
		if u.m!=null or not u.alive: continue
		houses[u.id]=true
		for q in u.job.get("queue",[]):
			now_q[q.id]={"team":u.team,"house":u.id,"what":str(q.get("study",q.get("kind","танк"))),"study":q.has("study"),"tank":q.has("hull"),"cost":float(q.get("cost",0.)),"elements":float(q.get("elements",0.))}
	var spent_back:=[]
	for team in sim.sides.size(): spent_back.append(sim.purses[team].refunded-refunded[team])
	for id in queues:
		if now_q.has(id): continue
		var q:Dictionary=queues[id]
		if q.cost<=0. and q.elements<=0.: continue
		var ok_:=false
		if not houses.has(q.house): ok_=true      # дом погиб вместе с очередью: так задумано
		elif q.study: ok_=sim.works.tech.sides[q.team].done.has(q.what) or sim.works.tech.known(q.team,q.what)
		elif q.tank: ok_=new_units.any(func(v): return v.team==q.team and v.kind=="tank")
		else: ok_=new_units.any(func(v): return v.team==q.team and v.kind==q.what)
		if not ok_ and spent_back[q.team]>=q.cost*.5-.01: ok_=true
		if not ok_ and not sim.out(q.team): raise("paid_nothing",q.team,q.house,q.what,"заказ №%d за %.0f М + %.0f Э исчез: ни результата, ни возврата"%[id,q.cost,q.elements])
	queues=now_q
	var now_p:={}
	for q in sim.works.build.plans: now_p[q.id]={"team":q.team,"cost":float(q.cost),"type":str(q.type)}
	for id in plans_:
		if now_p.has(id): continue
		var q:Dictionary=plans_[id]
		var ok_:bool=new_units.any(func(v): return v.team==q.team and v.kind==q.type) or spent_back[q.team]>=q.cost*.5-.01
		if not ok_ and not sim.out(q.team) and q.cost>0.: raise("paid_nothing",q.team,0,q.type,"заказ стройки за %.0f М исчез: ни площадки, ни возврата"%q.cost)
	plans_=now_p
	for team in sim.sides.size(): refunded[team]=sim.purses[team].refunded

# ---------- точка и конец партии ----------
func taken(_index:int,team:int,id:String):
	var b:Dictionary=sim.objects.cfg.buffs[id]
	var p=sim.purses[team]
	var bad:=""
	match str(b.get("give","")):
		"minerals":
			if p.income-income_[team]<float(b.amount)-.5: bad="обещано %d минералов, прибавка дохода %.0f"%[int(b.amount),p.income-income_[team]]
		"elements":
			if p.elements-elements_[team]<float(b.amount)-30.: bad="обещано %d элементов, прибавка %.0f"%[int(b.amount),p.elements-elements_[team]]
		"repair":
			if sim.units_of(team).any(func(u): return u.alive and u.kind=="tank" and u.body.hp<u.body.max_hp-.5): bad="ремонт не прошёл: есть побитый танк"
	if b.has("effect"):
		var want:Array=range(sim.sides.size()).filter(func(n): return not sim.out(n) and (sim.hostile(team,n) if b.get("enemy",false) else n==team))
		for n in want:
			if not sim.objects.effects.any(func(e): return e.team==n and e.buff==id): bad="эффект «%s» не наложен на сторону %d"%[id,n]
	if bad!="": raise("point_no_reward",team,_index,id,bad)

func ending():
	var fallen:bool=range(sim.sides.size()).any(func(n): return sim.bases[n]!=null and not sim.bases[n].alive)
	var left:int=sim.last_standing(range(sim.sides.size()).map(func(n): return sim.bases[n]==null or not sim.bases[n].alive),sim.camps)
	hold("match_not_ended",0,fallen and left>=0 and sim.winner<0,LOOK,5.,null,func(): return "штаб упал, а партия идёт",0,0,"партия")

# ---------- отчёт ----------
func gun_lines()->Array:
	var out:=[]
	for k in guns.keys():
		var q:Dictionary=guns[k]
		var stream:bool=q.gun in STREAMS
		var still:float=q.still_fired/q.still_seen if q.still_seen>0. else -1.
		var go:float=q.go_fired/q.go_seen if q.go_seen>0. else -1.
		var got:float=q.dealt/maxf(1.,q.nominal) if not stream and q.gun!="vulcan" else -1.
		out.append("  HUNTSTAT %s | стоящая: видел %.0f с, стрелял %.0f%% | едущая: видел %.0f с, стрелял %.0f%% | выстрелов %d, урон %.0f (%.0f%% от номинала), струя %.0f с | в стену %d | по стоящей мгновенных %d, мимо %d"%[
			k,q.still_seen,still*100.,q.go_seen,go*100.,q.shots,q.dealt,got*100.,q.firing,q.wall,q.flat,q.flat_miss])
	out.sort()
	return out

# Тревоги по пушке целиком: то, чего не увидеть на одном танке.
func gun_alarms():
	for k in guns.keys():
		var q:Dictionary=guns[k]
		if q.gun=="isida": continue
		if q.still_seen>=30. and q.go_seen>=30. and q.go_fired/q.go_seen<.4*(q.still_fired/q.still_seen):
			raise("gun_moving",-1,0,k,"по едущей цели стреляет %.0f%% времени, по стоящей %.0f%% (видел %.0f и %.0f с)"%[100.*q.go_fired/q.go_seen,100.*q.still_fired/q.still_seen,q.go_seen,q.still_seen])
		if not q.gun in STREAMS and q.gun!="vulcan" and q.shots>=30 and q.nominal>0. and q.dealt/q.nominal<.3:
			raise("gun_weak",-1,0,k,"урон %.0f%% от номинала за %d выстрелов"%[100.*q.dealt/q.nominal,q.shots])
		if q.wall>10 and q.wall>q.shots*.05: raise("gun_wall",-1,0,k,"%d из %d выстрелов в стену"%[q.wall,q.shots])
		if q.flat>=20 and q.flat_miss>q.flat*.2: raise("gun_through",-1,0,k,"по стоящей цели мимо %d из %d мгновенных выстрелов"%[q.flat_miss,q.flat])

func mirror()->String:
	var parts:=[]
	for team in sim.sides.size():
		var p=sim.purses[team]
		var s:Dictionary=sim.works.stats[team]
		parts.append("%d:mined=%d,income=%d,damage=%d,tanks=%d,lost=%d"%[team,int(p.mined),int(p.income),int(s.damage),s.tanks,s.lost])
	return "  HUNTMIRROR winner=%d length=%.0f | %s"%[sim.winner,sim.clock," | ".join(parts)]

func lines()->Array:
	var out:=[]
	var shown:={}
	for a in alarms:
		shown[a.rule]=shown.get(a.rule,0)+1
		if shown[a.rule]>MOST_LINES: continue
		out.append("  HUNT %s | %d | №%d %s | с %s по %s (%d с) | %s"%[a.rule,a.team,a.id,a.who,clock_(a.from),clock_(a.till),int(a.till-a.from),a.detail])
	var keys:=tally.keys()
	keys.sort()
	out.append_array(gun_lines())
	out.append(mirror())
	out.append("  HUNTSUM "+("тревог нет" if keys.is_empty() else ", ".join(keys.map(func(k): return "%s=%d"%[k,tally[k]]))))
	return out

# Один раз: на победе или по просьбе того, кто вёл партию.
func report():
	if reported: return
	gun_alarms()
	reported=true
	var text:=lines()
	for line in text: print(line)
	if file_!="":
		var f:=FileAccess.open(file_,FileAccess.WRITE)
		if f: f.store_string("\n".join(text)+"\n")
