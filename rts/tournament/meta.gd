extends RefCounted
# The facts of one match for the meta of the strategies (brief 437): where and when a side took its bases, T2, T3, its
# factories and turrets, its first blow at an enemy base and what came of it, the point in the middle, what went into
# which hull and gun, how much it lost of what it built, when the ore ran out. Only reads the match. The organizer's:
# nothing of it goes into a replay, the menu, a participant's folder or the player's files.
#   var meta=Meta.new(sim); ... meta.look() once a second of match time ...; var facts=meta.finish()
const Book=preload("res://rts/tournament/book.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const Q=preload("res://rts/paid_mod_quotes.gd")
const E=4.              # minerals an element is worth in these sums
const NEAR=60.          # metres from a headquarters or outpost: a blow there is a blow at a base
const WINDOW=60.        # seconds after the first blow that tell what came of it
const HOME=40.          # metres round the headquarters: the ore of the home base

var sim
var cost:Dictionary     # Book.parts: [minerals, elements] of every hull and gun
var sides:=[]
var known:={}           # unit id -> {team, kind, value}
var losses:=[]          # [second, team, value, building]
var ore_out:=-1.
var contact:=-1.

func _init(match_):
	sim=match_
	cost=Book.parts(sim)
	for n in sim.sides.size():
		sides.append({"bases":[],"t2":-1.,"t3":-1.,"factory":[],"laboratory":-1.,"workshop":-1.,"turrets":[],"strike":null,"tanks":0,
			"hulls":{},"guns":{},"combos":{},"built_value":0.,"lost_value":0.,"home_ore_out":-1.,"point":0,"point_first":-1.})
	sim.unit_gone.connect(gone)
	sim.wounded.connect(wounded)
	look()

func worth(u)->float:
	if u.kind=="tank":
		var h:Array=cost.hull.get(u.body.hull_type,[0,0])
		var g:Array=cost.gun.get(u.body.turret_type,[0,0])
		var sum:=float(h[0])+float(g[0])+E*(float(h[1])+float(g[1]))
		if PaidMods.on(sim.econ):
			var q:=Q.quote_kit(sim.econ,"new",{"hull":0,"gun":0},{"hull":u.body.hull_mod,"gun":u.body.turret_mod},clampi(sim.purses[u.team].tier,1,3))
			if q.ok: sum+=E*float(q.elements)
		return sum
	if u.kind=="hq" or not sim.econ.price.has(u.kind): return 0.
	return float(sim.econ.price[u.kind])+E*float(sim.econ.get("elements",{}).get(u.kind,0))

func place_of(p:Vector2)->int:
	var list:=Book.bases(sim)
	var best:=-1
	var far:=45.
	for i in list.size():
		var d:=p.distance_to(Vector2(list[i].point[0],list[i].point[1]))
		if d<far:
			far=d
			best=i
	return best

func add(side:Dictionary,key:String,id:String,value:float):
	var row:Dictionary=side[key].get(id,{"n":0,"value":0.})
	row.n+=1
	row.value=snappedf(row.value+value,.1)
	side[key][id]=row

# A thing that has come to stand: a tank or a worker when it is born, a building when it is finished.
func born(u):
	var side:Dictionary=sides[u.team]
	var value:=worth(u)
	known[u.id]={"team":u.team,"kind":u.kind,"value":value,"building":u.building()}
	side.built_value+=value
	var now:float=snappedf(sim.clock,.1)
	match u.kind:
		"tank":
			side.tanks+=1
			add(side,"hulls",u.body.hull_type,value)
			add(side,"guns",u.body.turret_type,value)
			add(side,"combos","%s+%s"%[u.body.hull_type,u.body.turret_type],value)
		# a new base is an outpost at a place of the map other than the home one: one beside the headquarters is no expansion
		"outpost":
			var place:=place_of(u.at)
			var home=sim.bases[u.team]
			side.bases.append({"t":now,"at":[snappedf(u.at.x,.1),snappedf(u.at.y,.1)],"place":place,"new":place>=0 and (home==null or place!=place_of(home.at))})
		"factory": side.factory.append(now)
		"laboratory": if side.laboratory<0.: side.laboratory=now
		"workshop": if side.workshop<0.: side.workshop=now
		"turret": side.turrets.append(now)

func gone(u):
	if u.team>=sides.size() or not known.has(u.id): return
	var killed:bool
	if u.c: killed=not u.body.alive or u.body.hp<=0.
	else: killed=u.hp_left<=.001
	if killed:
		var q:Dictionary=known[u.id]
		sides[q.team].lost_value+=q.value
		losses.append([sim.clock,q.team,q.value,q.building])
	known.erase(u.id)

func wounded(victim,by,_taken:float,_left:float):
	if victim==null or by==null or victim.team>=sides.size() or by.team>=sides.size() or not sim.hostile(by.team,victim.team): return
	if contact<0.: contact=snappedf(sim.clock,.1)
	if sides[by.team].strike!=null: return
	var at:Vector2=victim.pos()
	if not sim.units.values().any(func(u): return u.alive and u.team==victim.team and (u.kind=="hq" or u.kind=="outpost") and u.at.distance_to(at)<=NEAR): return
	sides[by.team].strike={"t":snappedf(sim.clock,.1)}

func look():
	for u in sim.units.values():
		if not u.alive or u.team>=sides.size() or known.has(u.id): continue
		if u.building() and u.progress<1.: continue
		born(u)
	var left:=0.
	for d in sim.works.deposits.list: if not d.endless and not d.dead: left+=d.left
	if left<1. and ore_out<0.: ore_out=snappedf(sim.clock,.1)
	for n in sides.size():
		var side:Dictionary=sides[n]
		var tier:int=sim.purses[n].tier
		if tier>=2 and side.t2<0.: side.t2=snappedf(sim.clock,.1)
		if tier>=3 and side.t3<0.: side.t3=snappedf(sim.clock,.1)
		var hq=sim.bases[n]
		if side.home_ore_out<0. and hq!=null:
			var home:=0.
			for d in sim.works.deposits.list:
				if not d.endless and not d.dead and d.at.distance_to(hq.at)<HOME: home+=d.left
			if home<1.: side.home_ore_out=snappedf(sim.clock,.1)

func finish()->Dictionary:
	look()
	var taken:Array=sim.objects.log if "log" in sim.objects else []
	for q in taken:
		var n:int=int(q[1])
		if n<0 or n>=sides.size(): continue
		sides[n].point+=1
		if sides[n].point_first<0.: sides[n].point_first=float(q[0])
	for n in sides.size():
		var strike=sides[n].strike
		if strike==null: continue
		var mine:=0.
		var theirs:=0.
		var houses:=0
		for q in losses:
			if q[0]<strike.t or q[0]>strike.t+WINDOW: continue
			if q[1]==n: mine+=q[2]
			elif sim.hostile(n,q[1]):
				theirs+=q[2]
				if q[3]: houses+=1
		strike.merge({"lost_own":snappedf(mine,.1),"lost_enemy":snappedf(theirs,.1),"enemy_buildings":houses,
			"result":"без потерь" if mine+theirs<1. else "удался" if theirs>mine else "отбит"})
	for side in sides:
		side.built_value=snappedf(side.built_value,.1)
		side.lost_value=snappedf(side.lost_value,.1)
	return {"sides":sides,"ore_out":ore_out,"first_contact":contact}
