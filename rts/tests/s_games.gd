extends "res://rts/tests/kit.gd"
# Brief 435: one match of the hard bot against itself under rules S, measured against the table of the brief.
#   godot --headless --path . --script rts/tests/s_games.gd -- <map>:<seed>:<swap>       swap 1: the seats change places
# The lines of a side start with two spaces (a series on GitHub keeps such lines); "J" lines are the bot's own notes.
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
const RulesMode=preload("res://rts/rules_mode.gd")
const Match=preload("res://rts/match.gd")
const LIMIT={"bases":5400.}     # game seconds: an hour and a half on the big map (owner, 2.01), an hour elsewhere
const STEP=.04
# Brief 450: the flags of Dot that one side alone gets; the fourth field of a part says which side.
const NEW:=["door","rush","workers","quality","freegun"]
var newside:=-1
var log_:=[{},{}]          # per side: measures
var notes:=[{},{}]         # per side: bot topic -> [first time, last data, count]
var tail:={"ore_out":-1.,"ore_full":0.,"ore":0.,"last_tank":[-1.,-1.],"last_hit":-1.,"quiet":0.}      # how the match dies down
var hurt:={}               # unit id -> health at the last look
var mods:=[[],[]]          # brief 450: the M of every tank that is gone, per side: [hull, gun]

func _initialize(): go.call_deferred()

func clock()->String: return "%d:%02d"%[int(sim.clock)/60,int(sim.clock)%60]
func mmss(t:float)->String: return "-" if t<0. else "%d:%02d"%[int(t)/60,int(t)%60]

func go():
	var part:PackedStringArray=(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else "bases:1:0").split(":")
	map_name=part[0]
	if part.size()>3: newside=part[3].to_int()
	var seed_:=part[1].to_int()
	var swap:=part.size()>2 and part[2]=="1"
	RulesMode.use("s")
	await stage()
	Economy.lifted=0
	s=load("res://rts/session.gd").new()
	root.add_child(s)
	var homes:Array=world.map.data.buildings.filter(func(q): return q.type=="hq").map(func(q): return int(q.team))
	homes.sort()
	if swap: homes.reverse()
	s.start(world,"duel",0,[{"faction":"green","hq":homes[0],"ally":0},{"faction":"purple","hq":homes[1],"ally":1}])
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	if newside>=0: give_new()
	var bots:=[]
	for team in 2:
		var b=Bot.join(sim,team,"hard",seed_)
		b.diagnostic_note=note.bind(team)
		bots.append(b)
		if team==newside and "quality" in NEW and b.p12_basic!=null: b.p12_basic.army_quality_v1=true
		log_[team]={"outposts":[],"haul":[],"home_low":-1.,"home_full":0.,"hidle":[0.,0.,0,""],"bidle":[0.,0.,0,""],"empty":0.,"endless":0.,"energy":0.,"plants":0,
			"lab":-1.,"t2":-1.,"t3":-1.,"tank2":-1.,"tank3":-1.,"shop":-1.,"perk":-1.,"turret_base":-1.,"at_home":-1.,"at_second":-1.,"at_any":[-1.,""],"stuck":[0.,""],"blocked":[],"made":0,"lost":0,"plans":[],"exit":[],"shut":0.,"shut_first":-1.,"fallen":0,"fallen_away":0,"fallen_shut":[],"hit_hq":-1.,"hit_post":-1.,"stands":[],"waves":[]}
	var econ:Dictionary=sim.econ
	sim.unit_added.connect(func(u):
		if u.kind!="tank" or u.team>1: return
		log_[u.team].made+=1
		tail.last_tank[u.team]=sim.clock
		tail.quiet=0.
		var need:=maxi(int(econ.tier.hull.get(u.body.hull_type,1)),int(econ.tier.gun.get(u.body.turret_type,1)))
		for n in [2,3]: if need>=n and log_[u.team]["tank%d"%n]<0.: log_[u.team]["tank%d"%n]=sim.clock)
	sim.unit_gone.connect(func(u):
		if u.team>1: return
		if u.kind=="tank":
			log_[u.team].lost+=1
			mods[u.team].append([int(u.body.hull_mod),int(u.body.turret_mod)])
		elif u.worker() and u.hp()<=0.:
			var w:Dictionary=log_[u.team]
			w.fallen+=1
			if u.pos().distance_to(hq(u.team).at)<=60.: return
			w.fallen_away+=1
			if shut(u.team): w.fallen_shut.append("%s %s at %s on %s"%[clock(),u.kind,u.pos().round(),aim_of(u)]))
	for t in 2:
		for d in own_ore(t): log_[t].home_full+=d.left
	for d in works.deposits.list: if not d.endless: tail.ore_full+=d.left
	var streak:={}           # unit id -> seconds of the same fault going on
	var next:=1.
	var minute:=300.
	var limit:=float(OS.get_environment("RTS_LIMIT")) if OS.has_environment("RTS_LIMIT") else float(LIMIT.get(map_name,3600.))      # a short look on the PC
	var began:=Time.get_ticks_msec()
	while sim.clock<limit and sim.winner<0:
		if Time.get_ticks_msec()-began>3700*1000:      # a slow runner: the verdicts are printed before the job is cut off
			print("  CUT by the wall clock at ",clock())
			break
		sim.step(STEP)
		if sim.clock<next: continue
		next+=1.
		for t in 2: measure(t,streak)
		dying()
		if sim.clock>=minute:
			minute+=300.
			for t in 2: line(t)
	for t in 2: line(t)
	var last:=maxf(tail.last_tank[0],tail.last_tank[1])
	print("  END of the match: ore gone from the map %s (%d of %d left), last tank built %s (side 0 %s, side 1 %s), last hit %s, tail %d s after the last tank, %d s of it with nobody hit"%[mmss(tail.ore_out),tail.ore,tail.ore_full,mmss(last),mmss(tail.last_tank[0]),mmss(tail.last_tank[1]),mmss(tail.last_hit),int(sim.clock-maxf(0.,last)),tail.quiet])
	print("  RESULT %s seed %d swap %d: winner %s, %s"%[map_name,seed_,int(swap),"none, not finished at the limit" if sim.winner<0 else "side %d (seat of hq %d, %s)"%[sim.winner,homes[sim.winner],"first" if sim.winner==0 else "second"],mmss(sim.clock)])
	for t in 2: verdict(t)
	for t in 2: learned(t)
	if newside>=0: print("  NEW side %d flags %s, winner %s"%[newside,str(NEW),"none" if sim.winner<0 else ("new" if sim.winner==newside else "old")])
	for t in 2:
		for topic in notes[t]:
			var q=notes[t][topic]
			print("  J side %d %s: first %s, times %d, last %s"%[t,topic,mmss(q[0]),q[2],str(q[1]).left(140 if topic!="k4_plan all_in_starved" and topic!="k4_plan" else 900)])
	print("END PASS ",passed," BAD ",failed)
	quit()

# The way out of the pocket of home: the part of the road to the other headquarters 60..135 m from the own one
# (on «Плато» the foot of the only way down lies about 120 m along the road).
func exit_of(t:int)->Array:
	var homes:Array=sim.bases
	if not homes[t] or not homes[1-t]: return []
	var from:Vector2=homes[t].at+homes[t].get_meta("front")*12.
	var way:PackedVector2Array=sim.field.route(from,homes[1-t].at+homes[1-t].get_meta("front")*12.)
	var out:Array=[]
	var at:=from
	var gone:=0.
	for point in way:      # the road comes in steps of a couple of metres
		gone+=at.distance_to(point)
		at=point
		if gone>=60. and gone<=135. and (out.is_empty() or point.distance_to(out[-1])>=6.): out.append(point)
	return out

# three tanks of the other side stand on that stretch: the way out is shut
func shut(t:int)->bool:
	return sim.units_of(1-t).filter(func(u): return u.alive and u.kind=="tank" and log_[t].exit.any(func(p): return u.pos().distance_to(p)<25.)).size()>=3

# ore on the map, the last blow, and the quiet seconds since the last tank came out
func dying():
	var left:=0.
	for d in works.deposits.list: if not d.endless and not d.dead: left+=d.left
	tail.ore=left
	if left<1. and tail.ore_out<0.: tail.ore_out=sim.clock
	var hit:=false
	for t in 2:
		for u in sim.units_of(t):
			if not u.alive: continue
			var now_hp:float=u.hp_left if u.building() else u.hp()      # a house with a gun keeps its health in hp_left
			if now_hp<hurt.get(u.id,now_hp)-.01:
				hit=true
				if u.kind=="hq" and log_[1-t].hit_hq<0.: log_[1-t].hit_hq=sim.clock
				if u.kind=="outpost" and log_[1-t].hit_post<0.: log_[1-t].hit_post=sim.clock
			hurt[u.id]=now_hp
	if hit: tail.last_hit=sim.clock
	else: tail.quiet+=1.

func note(topic:String,data:Array,team:int):
	if topic=="p12_basic" and data and str(data[0])=="plan_change": log_[team].plans.append("%s №%d %s/%s -> %s/%s (%s)"%[clock(),data[1],data[2],data[3],data[4],data[5],data[6]])
	if topic in ["wave","back"] and log_[team].waves.size()<16: log_[team].waves.append("%s %s"%[clock(),str(data).left(40)])
	var key:=topic+" "+str(data[0]) if data and data[0] is String else topic
	if topic=="build" and data.size()>1: key+=" "+str(data[1])      # the journal of the planner by the house
	if not notes[team].has(key): notes[team][key]=[sim.clock,data,0]
	notes[team][key][1]=data
	notes[team][key][2]+=1

# where an order was taking a worker
func aim_of(u)->String:
	var o:Dictionary=u.order
	var to=o.dep.at if o.get("dep")!=null else o.target.at if o.get("target")!=null and "at" in o.target else o.get("point",o.get("click"))
	var what:String=o.target.kind if o.get("target")!=null and "kind" in o.target else o.get("what","")
	return "%s %s %s"%[o.type,what,"" if to==null else str(Vector2(to).round())]

func nearest_ore(at:Vector2)->String:
	var best=null
	for d in works.deposits.list: if not d.endless and not d.dead and d.left>=1. and (best==null or d.at.distance_to(at)<best.at.distance_to(at)): best=d
	return "no ore left" if best==null else "ore %d at %d m"%[best.left,best.at.distance_to(at)]

# why a harvester stands: how far that ore is from a base of its own, and the nearest tank of the other side
func around(u)->String:
	var ore=null
	for d in works.deposits.list: if not d.endless and not d.dead and d.left>=1. and (ore==null or d.at.distance_to(u.pos())<ore.at.distance_to(u.pos())): ore=d
	var base:=INF;var foe:=INF
	for v in sim.units.values():
		if not v.alive: continue
		if ore!=null and v.team==u.team and v.kind in ["hq","outpost"]: base=minf(base,v.at.distance_to(ore.at))
		if v.kind=="tank" and sim.hostile(u.team,v.team): foe=minf(foe,v.pos().distance_to(u.pos()))
	return "base %d m from it, foe %d m"%[int(minf(base,999.)),int(minf(foe,999.))]

func own_ore(t:int)->Array:
	return works.deposits.list.filter(func(d): return not d.endless and d.at.distance_to(hq(t).at)<40.)

func measure(t:int,streak:Dictionary):
	var q:Dictionary=log_[t]
	var p=purse(t)
	var mine:Array=sim.units_of(t).filter(func(u): return u.alive)
	var homes:Array=sim.bases
	for u in mine:
		if u.kind=="outpost" and u.progress>=1. and not q.outposts.any(func(o): return o[1]==u.id):
			q.outposts.append([sim.clock,u.id,u.at])
		if u.kind=="laboratory" and u.progress>=1. and q.lab<0.: q.lab=sim.clock
		if u.kind=="workshop" and u.progress>=1. and q.shop<0.: q.shop=sim.clock
		if u.kind=="turret" and u.progress>=1. and q.turret_base<0. and mine.any(func(o): return o.kind=="outpost" and o.at.distance_to(u.at)<=32.): q.turret_base=sim.clock
	q.plants=maxi(q.plants,mine.filter(func(u): return u.kind=="powerplant" and u.progress>=1.).size())
	if p.tier>=2 and q.t2<0.: q.t2=sim.clock
	if p.tier>=3 and q.t3<0.: q.t3=sim.clock
	if q.perk<0. and works.tech.sides[t].done.keys().any(func(id): return works.tech.book.get(id,{}).get("kind","")=="perk"): q.perk=sim.clock
	var left:=0.
	for d in own_ore(t): left+=d.left
	if q.home_low<0. and left<q.home_full*.3: q.home_low=sim.clock
	# harvesters that haul at an outpost: two of them make it a working base
	for o in q.outposts:
		if o[1] in q.haul: continue
		var n:=mine.filter(func(u): return u.kind=="harvester" and u.order.get("dep")!=null and u.order.dep.at.distance_to(o[2])<27.).size()
		if n>=2:
			q.haul.append(o[1])
			o.append(sim.clock)
	# idle workers
	for u in mine:
		if not u.worker(): continue
		var idle:=false
		if u.kind=="harvester":
			idle=u.order.type=="idle" or (u.order.type=="gather" and u.job.state in ["idle","wait"])
		else: idle=u.order.type=="idle" and (u.m==null or u.m.arrived)
		var k:="i%d"%u.id
		streak[k]=streak.get(k,0.)+1. if idle else 0.
		var rec:Array=q.hidle if u.kind=="harvester" else q.bidle
		if streak[k]>rec[0]:
			rec[0]=streak[k]
			rec[3]="%s №%d at %s, %s %s"%[clock(),u.id,u.pos().round(),u.order.type,u.job.get("state","") if u.kind=="harvester" else ""]
		if streak[k]==61.:
			rec[2]+=1
			if u.kind=="harvester" and q.stands.size()<6: q.stands.append("%s №%d at %s, %s, %s"%[clock(),u.id,u.pos().round(),nearest_ore(u.pos()),around(u)])
		if u.kind=="harvester":
			var dep=u.order.get("dep")
			if u.order.type=="gather" and dep!=null:
				if dep.endless: q.endless+=1.
				var e:="e%d"%u.id
				streak[e]=streak.get(e,0.)+1. if dep.dead or (not dep.endless and dep.left<.5) else 0.
				if streak[e]>10.: q.empty+=1.
	# energy holds the factories: money for a light tank is there, a factory stands idle, the grid is full
	if p.minerals>=100. and p.supply()<p.cap() and p.spare()<p.energy_of("wasp") and mine.any(func(u): return u.kind=="factory" and u.progress>=1. and u.job.get("queue",[]).is_empty()): q.energy+=1.
	if q.exit.is_empty() and int(sim.clock)%10==1: q.exit=exit_of(t)      # the road exists only after the match has run a little
	if shut(t):
		q.shut+=1.
		if q.shut_first<0.: q.shut_first=sim.clock
	# the army: where it goes, who is stuck on a ramp
	var foe:=1-t
	var tanks:=mine.filter(func(u): return u.kind=="tank")
	var spots:=[["home",homes[foe].at if homes[foe] else Vector2.INF,60.]]
	for o in log_[foe].outposts: spots.append(["second",o[2],45.])
	for spot in spots:
		var n:=tanks.filter(func(u): return u.pos().distance_to(spot[1])<spot[2]).size()
		if n<3: continue
		var key:="at_"+str(spot[0])
		if q[key]<0.: q[key]=sim.clock
		if q.at_any[0]<0.: q.at_any=[sim.clock,spot[0]]
	var map=world.map
	for u in mine:
		if u.m==null or u.kind=="drone": continue
		var at:Vector2=u.pos()
		var on_:bool=map.ramps.any(func(r):
			var l=map.ramp_local(r,at)
			return l.x>0. and l.x<r.long and absf(l.y)<r.half)
		var halted:bool=on_ and not u.m.arrived and u.m.v.length()<.3 and absf(u.m.spin)<.1 and not (u.combat() and u.body.target!=null)
		var k:="s%d"%u.id
		streak[k]=streak.get(k,0.)+1. if halted else 0.
		if streak[k]>q.stuck[0]: q.stuck=[streak[k],"%s №%d at %s, %s"%[u.kind,u.id,at.round(),clock()]]
	# the way out of home: once a minute, is there still a road from the own gate to the other headquarters?
	if int(sim.clock)%60==0 and homes[t] and homes[foe]:
		var from:Vector2=homes[t].at+homes[t].get_meta("front")*12.
		var to:Vector2=homes[foe].at+homes[foe].get_meta("front")*12.
		var way:PackedVector2Array=sim.field.route(from,to)
		if way.is_empty() or way[-1].distance_to(to)>12.: q.blocked.append(clock())

func line(t:int):
	var p=purse(t)
	var mine:Array=sim.units_of(t).filter(func(u): return u.alive)
	var n=func(kind:String)->int: return mine.filter(func(u): return u.kind==kind).size()
	print("  %s side %d: M %d E %d T%d, energy %d/%d, harvesters %d, builders %d, tanks %d (made %d lost %d), outposts %d, separators %d, plants %d, factories %d, labs %d, turrets %d"%[
		clock(),t,p.minerals,p.elements,p.tier,p.used(),p.supply(),n.call("harvester"),n.call("builder"),n.call("tank"),log_[t].made,log_[t].lost,n.call("outpost"),n.call("separator"),n.call("powerplant"),n.call("factory"),n.call("laboratory"),n.call("turret")])

func verdict(t:int):
	var q:Dictionary=log_[t]
	var second:float=q.outposts[0][0] if q.outposts else -1.
	var hauling:float=q.outposts[0][3] if q.outposts and q.outposts[0].size()>3 else -1.
	var third:float=q.outposts[1][0] if q.outposts.size()>1 else -1.
	var w:="side %d "%t
	ok(w+"1 second base with harvesters",second>=0. and hauling>=0.,"outpost %s, two harvesters on it %s, third %s, home under 30%% at %s, outposts at %s"%[mmss(second),mmss(hauling),mmss(third),mmss(q.home_low),str(q.outposts.map(func(o): return o[2].round()))])
	ok(w+"2 no harvester idle for a minute",q.hidle[0]<=60.,"longest %d s (%s), times over a minute %d %s; dug empty %d s; builder longest %d s (%s)"%[q.hidle[0],q.hidle[3],q.hidle[2],str(q.stands),q.empty,q.bidle[0],q.bidle[3]])
	ok(w+"3 energy does not hold the factories",q.energy<=90.,"%d s of %d with money and a factory waiting for energy, most plants %d"%[q.energy,int(sim.clock),q.plants])
	ok(w+"4 laboratory, T2 and T3 tanks",q.lab>=0. and (q.t2<0. or q.tank2>=0.) and (q.t3<0. or q.tank3>=0.) and (q.t2>=0. or sim.clock<420.) and (q.t3>=0. or sim.clock<1200.),"lab %s, T2 %s, T2 tank %s, T3 %s, T3 tank %s"%[mmss(q.lab),mmss(q.t2),mmss(q.tank2),mmss(q.t3),mmss(q.tank3)])
	ok(w+"5 workshop, perk, turret at a base (after T2)",q.t2<0. or (q.shop>=0. and q.perk>=0. and q.turret_base>=0.),"workshop %s, perk %s, turret at a base %s"%[mmss(q.shop),mmss(q.perk),mmss(q.turret_base)])
	ok(w+"6 nobody sent to an endless crystal",q.endless==0.,"%d harvester-seconds"%q.endless)
	ok(w+"7 the army gets there and nobody sticks on a ramp",(q.at_any[0]>=0. or q.hit_hq>=0. or q.hit_post>=0.) and q.stuck[0]<=15.,"first blow on his headquarters %s, on his outpost %s; waves %s; first at a foe's base %s (%s), at his second %s, at his home %s; longest on a ramp %d s %s"%[mmss(q.hit_hq),mmss(q.hit_post),str(q.waves),mmss(q.at_any[0]),q.at_any[1],mmss(q.at_second),mmss(q.at_home),q.stuck[0],q.stuck[1]])
	ok(w+"8 the way out of home stays open",q.blocked.is_empty(),str(q.blocked.slice(0,5)))
	ok(w+"9 behind a shut door the workers are not sent out one by one",q.fallen_shut.size()<3,"exit stretch %s..%s; shut for %d s since %s; workers lost %d, away from home %d, away while shut %d %s"%[str(q.exit[0].round()) if q.exit else "-",str(q.exit[-1].round()) if q.exit else "-",q.shut,mmss(q.shut_first),q.fallen,q.fallen_away,q.fallen_shut.size(),str(q.fallen_shut.slice(0,6))])
	ok(w+"10 the plan changes no more than four times",q.plans.size()<=4,"%d changes %s"%[q.plans.size(),str(q.plans)])

func give_new():
	var k4:Dictionary=sim.econ.k4
	var keys:={"door":"p13_worker_door_v2","rush":"p13_rush_group_v2","radar":"radar_t1_shield4_v1","perk":"perk_value_v1","workers":"worker_queues_v1"}
	for f in keys:
		if f in NEW: k4[keys[f]]={"on":true,"teams":[newside]}
	if "freegun" in NEW:
		var paid:Dictionary=k4.paid_mods.duplicate()
		paid.free_gun_quote_v1=true
		paid.free_gun_teams=[newside]
		k4.paid_mods=paid

# Brief 450, only reads: what was studied and with which M the tanks of the match were.
func learned(t:int):
	var kinds:={}
	for id in works.tech.sides[t].done.keys():
		var k:String=str(works.tech.book.get(id,{}).get("kind","?"))
		kinds[k]=int(kinds.get(k,0))+1
	var all:Array=mods[t].duplicate()
	for u in sim.units_of(t):
		if u.alive and u.kind=="tank": all.append([int(u.body.hull_mod),int(u.body.turret_mod)])
	var top:=[0,0,0,0]
	var steps:=0
	for m in all:
		top[clampi(maxi(m[0],m[1]),0,3)]+=1
		steps+=m[0]+m[1]
	print("  X side %d learned: perks %d, percents %d, paid_mod %d, all %d; tanks %d, best M0 %d M1 %d M2 %d M3 %d, steps %d"%[t,int(kinds.get("perk",0)),int(kinds.get("percent",0)),int(kinds.get("paid_mod",0)),works.tech.sides[t].done.size(),all.size(),top[0],top[1],top[2],top[3],steps])
