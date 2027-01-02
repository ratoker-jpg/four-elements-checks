extends RefCounted
# When the bot wants a turret, a radar or an outpost, and where. It reads what a player reads: its own side, the ore of
# the map near its base, the starts marked on the map and the harm done to its own things.
const HOME=60.            # metres round the headquarters: the ore of the base
const LOW=2500.           # so little left in it and the far ore gets an outpost
const HELD=2              # turrets at the way into a base that is being hit
const HIT_FOR=240.        # seconds a hit is remembered
const AHEAD=24.           # metres from the headquarters towards the enemy
const SPARE=60.           # minerals over its price before a radar is bought
const NEAR=30.            # an enemy machine so close to a building of the own is a hit, with or without tanks at home
const TurretSupport=preload("res://rts/bot/k4_turret_support.gd")
var turret_support
var bot
var sim
var view
const Center=preload("res://rts/bot/k4_center.gd")
const Gate=preload("res://rts/bot/k4_capacity.gd")
const SRules=preload("res://rts/s_rules.gd")
var center=null
var hit=-1e9              # when the enemy was last at the own things

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	turret_support=TurretSupport.new(bot)

# Join registers this team's policy only after the bot has been registered as a computer seat.
func sync_center():
	if center!=null or not Gate.enabled(bot,"bot_center"): return
	var check=Center.new(bot)
	if not check.active(): return
	center=check
	sim.works.deposits.center_filters[bot.team]=Callable(center,"permitted")

func end_center():
	if center!=null:
		sim.works.deposits.center_filters.erase(bot.team)
		center.bot=null
		center=null

# Switched on, and not lately left for want of a place: one such must not stand in the way of the others.
func open(type:String)->bool: return sim.traits.rule(type).on and view.now()>=bot.base.no_room.get(type,0.)

# The next of the three worth building, "" for none.
func wanted()->String:
	# S already legally allows the radar at T1; do not unlock any other post early.
	if Gate.enabled(bot,"radar_t1_shield4_v1") and SRules.lab_tiers(sim.econ) and view.purse.tier==1:
		var p=view.purse
		var hq=view.hq()
		if bot.cfg.smart and hq!=null and hq.alive and open("radar") and bot.base.count("radar")<1 and not view.done("factory").is_empty():
			var reserve:float=maxf(SPARE,bot.base.saving)
			if p.shortage(p.price("radar")+reserve,p.elements_of("radar"))=="" and p.no_energy(p.energy_of("radar")+bot.base.worker_hold)=="":
				bot.tell("p17_radar_t1_shield4",["radar_t1_candidate",p.minerals,p.price("radar"),reserve,p.spare(),bot.base.worker_hold])
				return "radar"
	if sim.diagnostic_predicate((not bot.cfg.smart or view.purse.tier<2 or not view.hq().alive),bot.team,"posts:26:1"): return ""
	if sim.diagnostic_predicate((bot.war.defended>0.),bot.team,"posts:27:1"): hit=maxf(hit,bot.war.defended)
	var own=view.buildings()
	if sim.diagnostic_predicate((view.foe_tanks().any(func(u): return own.any(func(b): return b.pos().distance_to(u.pos())<NEAR))),bot.team,"posts:29:1"): hit=view.now()
	if center!=null and open("outpost") and center.wants_post(): return "outpost"
	if sim.diagnostic_predicate((open("outpost") and bot.base.count("outpost")<1 and view.done("separator").size()>0 and far_ore()!=null),bot.team,"posts:30:1"): return "outpost"
	# under S the turret opens at T2: one stands at the second base before anybody comes
	if open("turret") and bare_outpost()!=null: return "turret"
	if sim.diagnostic_predicate((open("turret") and (turret_support.choose(NEAR,HIT_FOR,HELD) if turret_support.active() else view.now()-hit<HIT_FOR and bot.base.count("turret")<HELD)),bot.team,"posts:31:1"): return "turret"
	if sim.diagnostic_predicate((open("radar") and bot.base.count("radar")<1 and view.done("factory").size()>0 and view.purse.minerals>=view.purse.price("radar")+SPARE),bot.team,"posts:32:1"): return "radar"
	return ""

# A finished outpost of the own with no turret, standing or planned, within the radius of a base; only under S from T2.
func bare_outpost():
	if not SRules.on(sim.econ,"turret_bases") or view.purse.tier<2: return null
	var reach:=float(SRules.cfg(sim.econ,"turret_bases").get("radius",32))
	var guns:Array=view.of("turret").map(func(u): return u.at)
	for q in sim.works.build.plans:
		if q.team==bot.team and q.type=="turret": guns.append(sim.works.build.centre(q.cell))
	for post in view.done("outpost"):
		if not guns.any(func(p): return p.distance_to(post.at)<=reach): return post
	return null

# Where to look for a place: Vector2.INF is round the headquarters.
func anchor(type:String)->Vector2:
	var hq=view.hq()
	if sim.diagnostic_predicate((type=="turret"),bot.team,"posts:38:1"):
		var post=bare_outpost()
		if post!=null:
			var foe=bot.war.rivals()
			return post.at+post.at.direction_to(foe[0].pos if foe else Vector2.ZERO)*10.
		if turret_support.active(): return turret_support.anchor()
		var starts=bot.war.rivals()
		return hq.at+hq.at.direction_to(starts[0].pos if starts else Vector2.ZERO)*AHEAD
	if sim.diagnostic_predicate((type=="outpost"),bot.team,"posts:41:1"):
		var d=far_ore()
		if sim.diagnostic_predicate((d),bot.team,"posts:43:2"): return d.at+d.at.direction_to(hq.at)*(d.r+9.)
	return Vector2.INF

# The deposit to take the outpost to, once the ore of the base runs out: the nearest of the others that the side has
# seen and that is not at somebody else's door.
func far_ore():
	if center!=null: return center.anchor_ore()
	var hq=view.hq()
	var deposits=sim.works.deposits
	if deposits.bot_late_expansion_enabled(bot.team):
		if not deposits.home_expansion_ready(bot.team): return null
	else:
		var left=0.
		for d in deposits.list:
			if sim.diagnostic_predicate((not d.dead and not d.endless and d.at.distance_to(hq.at)<HOME),bot.team,"posts:52:2"): left+=d.left
		if sim.diagnostic_predicate((left>=LOW),bot.team,"posts:53:1"): return null
	var best=INF
	var pick=null
	var foes=view.starts()
	for d in sim.works.deposits.list:
		if sim.diagnostic_predicate((d.dead),bot.team,"posts:58:2"): continue
		var far:float=d.at.distance_to(hq.at)
		if sim.diagnostic_predicate((far<HOME or far>=best or not view.explored(d.at) or foes.any(func(q): return d.at.distance_to(q.pos)<far)),bot.team,"posts:60:2"): continue
		best=far
		pick=d
	return pick
