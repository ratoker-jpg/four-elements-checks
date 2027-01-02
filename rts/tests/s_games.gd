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
var log_:=[{},{}]          # per side: measures
var notes:=[{},{}]         # per side: bot topic -> [first time, last data, count]
var tail:={"ore_out":-1.,"ore_full":0.,"ore":0.,"last_tank":[-1.,-1.],"last_hit":-1.,"quiet":0.}      # how the match dies down
var hurt:={}               # unit id -> health at the last look

func _initialize(): go.call_deferred()

func clock()->String: return "%d:%02d"%[int(sim.clock)/60,int(sim.clock)%60]
func mmss(t:float)->String: return "-" if t<0. else "%d:%02d"%[int(t)/60,int(t)%60]

func go():
	var part:PackedStringArray=(OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args() else "bases:1:0").split(":")
	map_name=part[0]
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
	var bots:=[]
	for team in 2:
		var b=Bot.join(sim,team,"hard",seed_)
		b.diagnostic_note=note.bind(team)
		bots.append(b)
		log_[team]={"outposts":[],"haul":[],"home_low":-1.,"home_full":0.,"hidle":[0.,0.,0,""],"bidle":[0.,0.,0,""],"empty":0.,"endless":0.,"energy":0.,"plants":0,
			"lab":-1.,"t2":-1.,"t3":-1.,"tank2":-1.,"tank3":-1.,"shop":-1.,"perk":-1.,"turret_base":-1.,"at_home":-1.,"at_second":-1.,"at_any":[-1.,""],"stuck":[0.,""],"blocked":[],"made":0,"lost":0}
	var econ:Dictionary=sim.econ
	sim.unit_added.connect(func(u):
		if u.kind!="tank" or u.team>1: return
		log_[u.team].made+=1
		tail.last_tank[u.team]=sim.clock
		tail.quiet=0.
		var need:=maxi(int(econ.tier.hull.get(u.body.hull_type,1)),int(econ.tier.gun.get(u.body.turret_type,1)))
		for n in [2,3]: if need>=n and log_[u.team]["tank%d"%n]<0.: log_[u.team]["tank%d"%n]=sim.clock)
	sim.unit_gone.connect(func(u): if u.kind=="tank" and u.team<2: log_[u.team].lost+=1)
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
	for t in 2:
		for topic in notes[t]:
			var q=notes[t][topic]
			print("  J side %d %s: first %s, times %d, last %s"%[t,topic,mmss(q[0]),q[2],str(q[1]).left(140)])
	print("END PASS ",passed," BAD ",failed)
	quit()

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
			if u.hp()<hurt.get(u.id,u.hp())-.01: hit=true
			hurt[u.id]=u.hp()
	if hit: tail.last_hit=sim.clock
	else: tail.quiet+=1.

func note(topic:String,data:Array,team:int):
	var key:=topic+" "+str(data[0]) if data and data[0] is String else topic
	if not notes[team].has(key): notes[team][key]=[sim.clock,data,0]
	notes[team][key][1]=data
	notes[team][key][2]+=1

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
		if streak[k]==61.: rec[2]+=1
		if u.kind=="harvester":
			var dep=u.order.get("dep")
			if u.order.type=="gather" and dep!=null:
				if dep.endless: q.endless+=1.
				var e:="e%d"%u.id
				streak[e]=streak.get(e,0.)+1. if dep.dead or (not dep.endless and dep.left<.5) else 0.
				if streak[e]>10.: q.empty+=1.
	# energy holds the factories: money for a light tank is there, a factory stands idle, the grid is full
	if p.minerals>=100. and p.spare()<p.energy_of("wasp") and mine.any(func(u): return u.kind=="factory" and u.progress>=1. and u.job.get("queue",[]).is_empty()): q.energy+=1.
	# the army: where it goes, who is stuck on a ramp
	var foe:=1-t
	var tanks:=mine.filter(func(u): return u.kind=="tank")
	var spots:=[["home",homes[foe].at if homes[foe] else Vector2.INF,45.]]
	for o in log_[foe].outposts: spots.append(["second",o[2],40.])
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
	ok(w+"2 no harvester idle for a minute",q.hidle[0]<=60.,"longest %d s (%s), times over a minute %d; dug empty %d s; builder longest %d s (%s)"%[q.hidle[0],q.hidle[3],q.hidle[2],q.empty,q.bidle[0],q.bidle[3]])
	ok(w+"3 energy does not hold the factories",q.energy<=90.,"%d s of %d with money and a factory waiting for energy, most plants %d"%[q.energy,int(sim.clock),q.plants])
	ok(w+"4 laboratory, T2 and T3 tanks",q.lab>=0. and (q.t2<0. or q.tank2>=0.) and (q.t3<0. or q.tank3>=0.) and (q.t2>=0. or sim.clock<420.),"lab %s, T2 %s, T2 tank %s, T3 %s, T3 tank %s"%[mmss(q.lab),mmss(q.t2),mmss(q.tank2),mmss(q.t3),mmss(q.tank3)])
	ok(w+"5 workshop, perk, turret at a base (after T2)",q.t2<0. or (q.shop>=0. and q.perk>=0. and q.turret_base>=0.),"workshop %s, perk %s, turret at a base %s"%[mmss(q.shop),mmss(q.perk),mmss(q.turret_base)])
	ok(w+"6 nobody sent to an endless crystal",q.endless==0.,"%d harvester-seconds"%q.endless)
	ok(w+"7 the army gets there and nobody sticks on a ramp",q.at_any[0]>=0. and q.stuck[0]<=15.,"first at a foe's base %s (%s), at his second %s, at his home %s; longest on a ramp %d s %s"%[mmss(q.at_any[0]),q.at_any[1],mmss(q.at_second),mmss(q.at_home),q.stuck[0],q.stuck[1]])
	ok(w+"8 the way out of home stays open",q.blocked.is_empty(),str(q.blocked.slice(0,5)))
