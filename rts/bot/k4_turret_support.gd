extends RefCounted
# Optional Hard gameplay policy. It places only a normal, paid, unlocked turret via Base/Spots/Construct.
const Support=preload("res://rts/bot/k4_t3_support.gd")
const SRules=preload("res://rts/s_rules.gd")
var bot_ref:WeakRef
var bot:
	get: return bot_ref.get_ref() if bot_ref!=null else null
var sim
var view
var node=null
var last_threat={}          # own node id -> when visible enemy threatened it

func _init(bot_):
	bot_ref=weakref(bot_)
	sim=bot.sim
	view=bot.view

# Under S the turret opens at T2 without a study and belongs to a base: this policy of T3 has nothing to say there.
func active()->bool: return Support.active(bot,"turret") and not SRules.on(sim.econ,"turret_bases")

func eligible()->bool:
	return view.purse.tier>=3 and sim.econ.get("k4",{}).get("turret_rule",{}).get("on",false)==true and sim.works.tech.known(bot.team,"open_turret")

func reach()->float: return float(sim.traits.rule("turret").range)

func covered(at:Vector2)->bool:
	if view.of("turret").any(func(u): return u.at.distance_to(at)<=reach()): return true
	return sim.works.build.plans.any(func(q): return q.team==bot.team and q.type=="turret" and sim.works.build.centre(q.cell).distance_to(at)<=reach())

func choose(near:float,memory:float,limit:int)->bool:
	node=null
	if not eligible():
		bot.tell("t3_turret",["not_t3_or_not_studied"])
		return false
	if bot.base.count("turret")>=limit:
		bot.tell("t3_turret",["cap"])
		return false
	var own=[]
	for kind in ["outpost","hq","separator","factory"]: own.append_array(view.done(kind))
	var foes=view.foe_tanks().filter(func(e): return e.alive and sim.visible_to(bot.team,e))
	var workers=view.of("harvester")
	var picks=[]
	for b in own:
		var n=foes.filter(func(e): return e.pos().distance_to(b.at)<=near).size()
		if n>0: last_threat[b.id]=view.now()
		if view.now()-float(last_threat.get(b.id,-1e9))>=memory or covered(b.at): continue
		# A working forward node is a valuable investment; otherwise the threatened headquarters is first.
		var crew=workers.filter(func(u): return u.pos().distance_to(b.at)<=near).size() if b.kind=="outpost" else 0
		var priority=3 if b.kind=="outpost" and crew>0 else 2 if b.kind=="hq" else 1
		picks.append({"b":b,"score":priority,"n":n,"crew":crew})
	for id in last_threat.keys():
		if not own.any(func(b): return b.id==id) or view.now()-float(last_threat[id])>=memory: last_threat.erase(id)
	picks.sort_custom(func(a,b):
		if a.score!=b.score: return a.score>b.score
		if a.n!=b.n: return a.n>b.n
		if a.crew!=b.crew: return a.crew>b.crew
		return a.b.id<b.b.id)
	if picks.is_empty():
		bot.tell("t3_turret",["no_uncovered_threatened_own_node"])
		return false
	node=picks[0].b
	bot.tell("t3_turret",["defend_own_node",node.id,node.kind,picks[0].n,picks[0].crew,last_threat[node.id]])
	return true

func anchor()->Vector2:
	return node.at if node!=null and node.alive else Vector2.INF

# Cheap filter before the ordinary expensive placement checks. Existing Construct remains authoritative.
func site(c:Vector2)->bool:
	return node!=null and node.alive and eligible() and not covered(node.at) and c.distance_to(node.at)<=reach() and view.explored(c) and sim.works.build.on_own(bot.team,c,float(sim.econ.size.turret[0]))
