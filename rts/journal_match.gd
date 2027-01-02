extends RefCounted
# The course of a match in the journal of the player (288), so that it can be told afterwards without asking him.
# Made by rts/journal.gd for the match it follows, stepped once a frame. A line "ход" for every side each STEP
# seconds of the match, a line "событие" when something happens. It only reads what the game already knows: the units are
# heard of through the signals of the match, the one walk over them is that of the STEP line. A line is
# "t=<seconds of the match> | word | key=value ...", which scripts/coord/play_report.py reads.
const Names=preload("res://rts/names.gd")
const STEP=5.         # seconds of the match between two lines of its course
const LOOK=.5         # between two looks at the tanks of the player
const STILL=4.        # a tank with an order to drive that has not moved for so long
const MOVED=1.5       # metres: recoil and hits rock a tank by less, a driving one does several times that in a look
const TURN=5.         # degrees a shot of a Corsair has turned its hull
const KEPT=60.        # a match this long keeps its file for good
const STEEP=16.       # degrees: a barrel of a rail gun raised higher than this is counted (brief 289)
const DRIVES=["move","attack_move","patrol"]
var log
var shell
var session
var sim
var mine={}           # tank id of the player -> [unit, where it was last seen moving, since when, told]
var corsairs={}       # tank id -> {"u","shots","kick","from","side","hp"}
var rails={}          # tank id of a rail gun -> [unit, shots seen]
var aimed=[]          # a side -> [seconds its rail guns aimed, of them steep, shots, of them steep], from the start
var struck={}         # id of a tank -> [id of the crew that struck it last or 0, who it was in words, its side or -1]
var at_:=0.           # the clock of the last step: the match may be gone before it is put away
var kills=PackedInt32Array()
var tiers=PackedInt32Array()
var next_step=0.
var next_look=0.
var ended=false
var fought=false
var kept=false
var marks={}          # speed, world standing, window of the developer, the match touched

func _init(log_,shell_,session_):
	log=log_
	shell=shell_
	session=session_
	sim=session.sim
	for n in sim.sides.size():
		kills.append(0)
		tiers.append(sim.purses[n].tier)
		aimed.append([0.,0.,0,0])
	for u in sim.units.values(): if u.kind=="tank": watch(u)
	sim.unit_added.connect(added)
	sim.unit_gone.connect(gone)
	sim.note.connect(noted)
	sim.surrendered.connect(gave_up)
	sim.works.built.connect(built)
	sim.works.upgraded.connect(upgraded)
	sim.works.tech.event.connect(studied)
	head()

# ---------- words ----------
func line(what:String,more:String): log.put(what,"t=%.0f | %s"%[sim.clock if is_instance_valid(sim) else at_,more])
func event(what:String,more:=""): line("событие",what+("" if more=="" else " | "+more))
static func kind_name(kind:String)->String: return Names.BUILDINGS.get(kind,Names.WORKERS.get(kind,kind))
static func pair(hull:String,gun:String)->String: return "%s+%s"%[Names.HULLS.get(hull,hull),Names.GUNS.get(gun,gun)]
static func tank_words(u)->String:
	var t=u.body
	return "%s M%d/%d"%[pair(t.hull_type,t.turret_type),t.hull_mod,t.turret_mod]
static func place(p:Vector2)->String: return "(%d,%d)"%[roundi(p.x),roundi(p.y)]

# What the match was set up with: enough to try it again.
func head():
	var bots:=[]
	for p in sim.parts:
		if "level" in p and "rng" in p and "team" in p: bots.append("%d %s зерно %d"%[p.team,p.level,p.rng.seed])
	var o=shell.options
	line("партия","зерно=%d | боты=%s | свет=%s | сборка=%s"%[sim.rng.seed,"; ".join(bots) if bots else "нет",sim.day_mode if sim.day_mode!="" else "как в правилах",
		log.Build.label() if log.Build.label()!="" else "без номера"])
	var rules:Dictionary=preload("res://rts/rules.gd").used
	if rules: line("числа","файл=%s | %s"%[rules.file,JSON.stringify(rules.data)])
	line("настройки","прокрутка=%.1f | масштаб_плашек=%.2f | качество=%d тени=%d рендер=%.2f кадры=%d синхронизация=%s | подсказки=%s"%[o.scroll,o.zoom,o.quality,o.shadows,o.render,o.fps,o.vsync,o.goals])

# ---------- coming and going ----------
func watch(u):
	if u.team==sim.player: mine[u.id]=[u,Vector2.INF,0.,false]
	if u.body.turret_type=="railgun": rails[u.id]=[u,-1]
	if u.body.hull_type=="hornet": corsairs[u.id]={"u":u,"shots":-1,"kick":0.,"from":-1.,"side":0.,"hp":0.}

func added(u):
	if u.kind!="tank": return
	watch(u)
	event("танк вышел","сторона=%d | танк=%s | №=%d"%[u.team,tank_words(u),u.id])

func gone(u):
	mine.erase(u.id)
	corsairs.erase(u.id)
	rails.erase(u.id)
	if u.kind=="tank":
		var t=u.body
		var by=struck.get(t.get_instance_id())
		struck.erase(t.get_instance_id())
		if t.hp>0.:
			event("танк убран","сторона=%d | танк=%s | №=%d"%[u.team,tank_words(u),u.id])
			return
		if by!=null and by[2]>=0: kills[by[2]]+=1
		event("танк погиб","сторона=%d | танк=%s | №=%d | место=%s | от=%s"%[u.team,tank_words(u),u.id,place(u.pos()),by[1] if by else "неизвестно"])
	elif u.worker():
		if u.hp_left<=0.: event("рабочий погиб","сторона=%d | кто=%s | место=%s"%[u.team,kind_name(u.kind),place(u.pos())])
	elif u.building():
		var more:="сторона=%d | что=%s | место=%s"%[u.team,kind_name(u.kind),place(u.at)]
		if u.kind=="hq" and u.hp_left<=0.: event("штаб пал",more)
		elif u.hp_left<=0.: event("разрушено",more)
		else: event("продано" if u.progress>=1. else "стройка отменена",more)

# Harm between tanks (rts/duel_fight.gd): who struck last is who the fallen one is put down to. `by` null is a blast,
# or the burn of one who is gone. No hold is kept on a crew: the game must lose it when it would (a burn asks by its id
# whether the one who lit it is still there).
func hit(t,by,ramming:bool):
	var key:int=t.get_instance_id()
	if by==null:
		if not (t.has_meta("posthumous") or t.heat>0.): struck[key]=[0,"взрыв",-1]
		elif not struck.has(key): struck[key]=[0,"огонь",-1]
		return
	var was=struck.get(key)
	var who:int=by.get_instance_id()
	if was!=null and was[0]==who and not ramming: return
	if not is_instance_valid(by.tank): return      # his machine is put away: a shell or a fire of his still works
	var u=sim.unit_of(by.tank)
	var gun:String=Names.GUNS.get(by.tank.turret_type,by.tank.turret_type)
	struck[key]=[who,"%s, %s №%d стороны %d%s"%[gun,Names.HULLS.get(by.tank.hull_type,by.tank.hull_type),u.id if u else 0,by.team,", тараном" if ramming else ""],by.team]
	if fought: return
	var victim=sim.unit_of(t)
	if victim and sim.hostile(by.team,victim.team):
		fought=true
		event("первая драка","стороны=%d и %d | место=%s"%[by.team,victim.team,place(victim.pos())])

func gave_up(team:int): event("сдался","сторона=%d"%team)
func built(u): event("построено","сторона=%d | что=%s | место=%s"%[u.team,kind_name(u.kind),place(u.at)])
func upgraded(u,part:String):
	if u.kind!="tank": return
	event("уровень","сторона=%d | танк=%s | №=%d | поднят=%s"%[u.team,tank_words(u),u.id,"корпус" if part=="hull" else "пушка"])
func studied(team:int,what:String,id:String):
	if what!="studied": return
	var key:String=sim.works.tech.book.get(id,{}).get("words",id)
	var name_:String=Names.PERKS[key][0] if Names.PERKS.has(key) else id
	if id.begins_with("open_"):
		var k:=id.trim_prefix("open_")
		name_="открыт %s"%Names.HULLS.get(k,Names.GUNS.get(k,k))
	event("изучено","сторона=%d | что=%s | код=%s"%[team,name_,id])
# What the game tells the player himself: trouble of a builder, a level, an alarm of its own.
func noted(team:int,text:String):
	if team==sim.player: event("игра сообщает",text)

func finish(result:Dictionary):
	if ended: return
	ended=true
	course()
	var winners:=range(sim.sides.size()).filter(func(n): return sim.won(n))
	event("конец","победитель=%s | итог=%s | причина=%s"%[",".join(winners.map(func(n): return str(n))) if winners else "никто","победа" if result.get("won") else "поражение",result.get("text","")])

# The match is put away, or the game is left in the middle of it.
func leave(quitting:bool):
	if ended: return
	ended=true
	if is_instance_valid(sim): course()
	event("прервана","как=%s"%("выход из игры" if quitting else "выход в меню"))

# ---------- time ----------
func step():
	var now:float=sim.clock
	if rails: aim(clampf(now-at_,0.,1.))
	at_=now
	if corsairs: shots(now)
	if now>=next_look:
		next_look=now+LOOK
		look(now)
	if now>=next_step:
		next_step=now+STEP-fposmod(now,STEP)
		course()
	if not kept and now>=KEPT:
		kept=true
		log.keep()
	developer()

# What makes a stretch of the match no measure of play: speed, a standing world, the window of the developer.
func developer():
	var dev=shell.dev
	mark("скорость",Engine.time_scale,1.)
	mark("мир стоит",session.controls.still,false)
	mark("окно разработчика",dev!=null and dev.open,false)
	mark("вмешательство",shell.cheated,false)
func mark(key:String,value,usual):
	var was=marks.get(key,usual)
	if was==value: return
	marks[key]=value
	event("пометка","%s=%s"%[key,str(value).replace("true","да").replace("false","нет")])

# The tanks of the player that were told to drive and do not, and the levels of the sides.
func look(now:float):
	for n in tiers.size():
		if sim.purses[n].tier!=tiers[n]:
			tiers[n]=sim.purses[n].tier
			event("второй тир" if tiers[n]==2 else "третий тир","сторона=%d | тир=%d"%[n,tiers[n]])
	for id in mine:
		var q:Array=mine[id]
		var u=q[0]
		var m=u.m
		if m==null: continue
		var o:Dictionary=u.order
		var drives:bool=o.type in DRIVES and not o.get("fighting",false) and not m.pinned and not m.anchored
		if not drives or q[1]==Vector2.INF or m.p.distance_to(q[1])>MOVED:
			if q[3]: event("танк поехал","№=%d | стоял=%.0f | приказ=%s"%[id,now-q[2],o.type])
			q[1]=m.p if drives else Vector2.INF
			q[2]=now
			q[3]=false
		elif not q[3] and now-q[2]>=STILL:
			q[3]=true
			var goal=o.get("point",o.get("b") if o.get("leg",0)==1 else o.get("a"))
			event("танк стоит","№=%d | танк=%s | место=%s | приказ=%s | до_цели=%d"%[id,tank_words(u),place(m.p),o.type,roundi(m.p.distance_to(goal)) if goal is Vector2 else -1])

# A shot of a Corsair that turned its own hull by recoil: tank.gd counts what recoil and blows have turned it.
func shots(now:float):
	for id in corsairs:
		var q:Dictionary=corsairs[id]
		var u=q.u
		if u.c==null: continue
		var t=u.body
		if q.from<0.:
			if q.shots>=0 and u.c.shots!=q.shots:
				q.from=now
				q.side=rad_to_deg(wrapf(t.turret.rotation.y,-PI,PI))
				q.hp=t.hp
			else: q.kick=t.kick_turn
			q.shots=u.c.shots
		elif now-q.from>=1. or (now-q.from>=.1 and t.yaw_kick==0.):
			var turned:float=rad_to_deg(t.kick_turn-q.kick)
			if absf(turned)>TURN:
				event("отдача","сторона=%d | танк=%s | №=%d | корпус=%.0f | башня=%.0f%s"%[u.team,tank_words(u),id,absf(turned),absf(q.side)," | в это время по нему попали" if t.hp<q.hp else ""])
			q.from=-1.
			q.kick=t.kick_turn
			q.shots=u.c.shots

# How steep the rail guns are held: a gun aims while it sees a mark within its reach.
func aim(dt:float):
	for id in rails:
		var q:Array=rails[id]
		var u=q[0]
		if u.c==null: continue
		var t=u.body
		var into:Array=aimed[u.team]
		var steep:bool=t.turret.rotation.x>deg_to_rad(STEEP)
		var foe=u.c.foe
		if dt>0. and is_instance_valid(foe) and foe.alive and u.c.clear and t.position.distance_to(foe.position)<=t.weapon_range:
			into[0]+=dt
			if steep: into[1]+=dt
		if q[1]>=0 and u.c.shots>q[1]:
			into[2]+=u.c.shots-q[1]
			if steep: into[3]+=u.c.shots-q[1]
		q[1]=u.c.shots

# ---------- the line of the course ----------
func course():
	var sides:=[]
	for n in sim.sides.size(): sides.append({"tanks":{},"army":0.,"factories":[],"builders":[],"diggers":0,"idle":0})
	for u in sim.units.values():
		if not u.alive or u.team>=sides.size(): continue
		var q:Dictionary=sides[u.team]
		var purse=sim.purses[u.team]
		if u.kind=="tank":
			var key:=tank_words(u)
			q.tanks[key]=q.tanks.get(key,0)+1
			q.army+=purse.tank_price(u.body.hull_type,u.body.turret_type)*(1.+.12*(u.body.hull_mod+u.body.turret_mod))*(.4+.6*u.body.hp/u.body.max_hp)
		elif u.kind=="harvester":
			q.diggers+=1
			if not u.order.type in ["gather","return_cargo"] or u.job.state in ["idle","wait"]: q.idle+=1
		elif u.kind=="builder": q.builders.append(building_words(u))
		elif u.kind=="factory": q.factories.append(factory_words(u))
	for n in sides.size():
		var q:Dictionary=sides[n]
		var purse=sim.purses[n]
		var st=sim.works.stats[n]
		var study=sim.works.research[n]
		var rail:Array=aimed[n]
		var high:=" | рельса_выше_16=наведение %d%% из %.0f с, выстрелы %d из %d"%[roundi(rail[1]*100./maxf(rail[0],.001)),rail[0],rail[3],rail[2]] if rail[0]>0. or rail[2] else ""
		line("ход","сторона=%d%s | минералы=%d | элементы=%d | энергия=%d/%d | тир=%d | добыто=%d | армия=%d | танки=%s | потери=%d | убил_танков=%d | убил_других=%d | заводы=%s | строитель=%s | сборщики=%d | стоят=%d%s%s%s"%[
			n," ты" if n==sim.player else "",int(purse.minerals),int(purse.elements),purse.used(),purse.supply(),purse.tier,int(purse.mined),int(q.army),
			", ".join(q.tanks.keys().map(func(k): return "%s x%d"%[k,q.tanks[k]])) if q.tanks else "нет",
			sim.losses[n],kills[n],st.killed,"; ".join(q.factories) if q.factories else "нет","; ".join(q.builders) if q.builders else "нет",q.diggers,q.idle,
			" | наука=T%d"%study.tier if study else "",high,heap_words(n)+(" | выбыл" if sim.out(n) else "")])

# economy.r2 only: the heap and the separators.
func heap_words(team:int)->String:
	if not preload("res://rts/r2.gd").on(sim.econ): return ""
	var seps=sim.units_of(team).filter(func(u): return u.kind=="separator" and u.progress>=1.)
	return " | запас=%d | сепараторы=%s"%[int(sim.purses[team].stock),", ".join(seps.map(func(u): return "T%d %s"%[u.job.get("level",1),"эл" if u.job.get("mode",0) else "мин"])) if seps else "нет"]

func factory_words(b)->String:
	if b.progress<1.: return "строится"
	if sim.works.tech.refitting(b): return "переоснащается"
	var queue:Array=b.job.queue
	if queue.is_empty(): return "простой"
	var q:Dictionary=queue[0]
	var what:String=kind_name(q.kind) if q.has("kind") else pair(q.get("hull",""),q.get("gun",""))
	var dark:bool=sim.purses[b.team].deficit()
	return "%s %s%s"%["без энергии, ждёт" if dark else "делает",what," (+%d в очереди)"%(queue.size()-1) if queue.size()>1 else ""]

func building_words(u)->String:
	var o:Dictionary=u.order
	if o.type=="build":
		var what:String=kind_name(o.get("what",""))
		return ("строит " if u.job.state=="build" else "едет строить ")+what
	return "свободен" if o.type in ["idle","hold","stop"] else "едет"
