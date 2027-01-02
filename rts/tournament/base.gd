extends "res://rts/tests/kit.gd"
# What every tournament run shares: its rules (the profile of limits.json and overlay.json over it: no faction bonuses)
# and the laying out of a training position. The usual game reads neither.
const RulesMode=preload("res://rts/rules_mode.gd")
const Book=preload("res://rts/tournament/book.gd")
const OVERLAY="res://rts/tournament/overlay.json"
const Orders=preload("res://rts/orders.gd")
const SRules=preload("res://rts/s_rules.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const Commands=preload("res://rts/tournament/gateway.gd")

# The map too (limits.map, "Плато"), unless RTS_MAP or a training position names another one.
func rules_of_the_tournament(limits:Dictionary,map:=""):
	OS.set_environment("RTS_RULES",OVERLAY)
	RulesMode.use(str(limits.profile))
	if map!="": map_name=map
	elif not OS.has_environment("RTS_MAP"): map_name=str(limits.get("map","duel"))

# Which orders can work at all under these rules, and for which kinds: the game's own table of who takes what, less
# what the rules have switched off (the order would only ever come back with a refusal).
func orders_of()->Dictionary:
	var out:={}
	var kinds:Array=Orders.CAN.keys()
	var paired:Array=works.tech.book.values().filter(func(q): return q.kind=="pair").map(func(q): return q.of)
	for type in Commands.COMMANDS:
		var who:=kinds.filter(func(k): return sim.orders.can(k,type))
		match type:
			"attack_move": who+=["builder","harvester"]      # a worker just drives (orders.gd)
			"research": if SRules.lab_tiers(sim.econ): who=[]
			"factory_level": if not FactoryLevels.on(sim.econ): who=[]
			"upgrade": if SRules.on(sim.econ,"turret_bases"): who.erase("turret")
			"modification": if FactoryLevels.on(sim.econ) or PaidMods.on(sim.econ): who.erase("factory")
			"pace": who=who.filter(func(k): return k!="hq" and k!="workshop" and int(sim.econ.energy.get(k,0))>0)
			"refit": who=who.filter(func(k): return k=="separator" or preload("res://rts/k4_building_levels.gd").on(sim.econ,k) or k in paired)
		if who: out[type]=who
	return out

# ---------- a short training position instead of a whole match ----------
# {"seconds":90,"day":"day","sides":[{"tanks":[{"hull","gun","m","at":[x,z],"hp":0..1}],"harvesters":[[x,z]],
#  "buildings":[{"type","at":[x,z]}],"minerals":0}, {...}]}. Only the headquarters of the usual start stay.
var scene_before:=[0.,0.]
func set_scene(scene:Dictionary)->String:
	if scene.has("day") and sim.day: sim.day.mode=str(scene.day)
	for u in sim.units.values():
		if u.building(): continue
		sim.forget(u)
		# its crew leaves the fight with it, as in bury(): a crew without a machine broke the fight's own books
		if u.c!=null:
			sim.fight.remove(u.c)
			sim.fleet.of.erase(u.body)
		sim.fleet.remove(u.m)
		u.body.hide()
	for n in 2:
		var side:Dictionary=scene.sides[n]
		var p=sim.purses[n]
		if side.has("minerals"): p.minerals=float(side.minerals)
		if side.has("elements"): p.elements=float(side.elements)
		for q in side.get("buildings",[]):
			var cell:Vector2i=sim.works.build.cell_of(Vector2(q.at[0],q.at[1]))
			put(n,str(q.type),cell)
		for at in side.get("harvesters",[]):
			if sim.spawn_worker(n,"harvester",Vector2(at[0],at[1]),Vector2.DOWN)==null: return "не встал сборщик"
		for q in side.get("tanks",[]):
			var at:=Vector2(q.at[0],q.at[1])
			var u=sim.spawn_tank(n,[q.hull,q.gun,int(q.get("m",0)),int(q.get("m",0))],at,(-at).normalized() if at!=Vector2.ZERO else Vector2.DOWN)
			if u==null: return "не встал танк %s"%str(q)
			u.body.hp*=clampf(float(q.get("hp",1.)),.01,1.)
			u.seen_hp=u.body.hp
	scene_before=[worth(0),worth(1)]
	return ""

# Minerals of the tanks and workers of a side, by the share of their health; elements count as four minerals.
func worth(n:int)->float:
	var sum:=0.
	var cost:Dictionary=Book.parts(sim)
	for u in sim.units_of(n):
		# builders come back by themselves: they are not counted
		if not u.alive or u.building() or u.kind=="builder": continue
		var price:=0.
		if u.kind=="tank": for q in [cost.hull.get(u.body.hull_type,[0,0]),cost.gun.get(u.body.turret_type,[0,0])]: price+=float(q[0])+4.*float(q[1])
		else: price=float(sim.purses[n].price(u.kind))
		sum+=price*u.hp()/maxf(1.,u.max_hp())
	return sum

func scene_score()->Dictionary:
	var left:=[roundf(worth(0)),roundf(worth(1))]
	return {"left":left,"lost":[roundf(scene_before[0])-left[0],roundf(scene_before[1])-left[1]]}

