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
var bot
var sim
var view
var hit=-1e9              # when the enemy was last at the own things

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

# Switched on, and not lately left for want of a place: one such must not stand in the way of the others.
func open(type:String)->bool: return sim.traits.rule(type).on and view.now()>=bot.base.no_room.get(type,0.)

# The next of the three worth building, "" for none.
func wanted()->String:
	if not bot.cfg.smart or view.purse.tier<2 or not view.hq().alive: return ""
	if bot.war.defended>0.: hit=maxf(hit,bot.war.defended)
	var own=view.buildings()
	if view.foe_tanks().any(func(u): return own.any(func(b): return b.pos().distance_to(u.pos())<NEAR)): hit=view.now()
	if open("outpost") and bot.base.count("outpost")<1 and view.done("separator").size()>0 and far_ore()!=null: return "outpost"
	if open("turret") and view.now()-hit<HIT_FOR and bot.base.count("turret")<HELD: return "turret"
	if open("radar") and bot.base.count("radar")<1 and view.done("factory").size()>0 and view.purse.minerals>=view.purse.price("radar")+SPARE: return "radar"
	return ""

# Where to look for a place: Vector2.INF is round the headquarters.
func anchor(type:String)->Vector2:
	var hq=view.hq()
	if type=="turret":
		var starts=bot.war.rivals()
		return hq.at+hq.at.direction_to(starts[0].pos if starts else Vector2.ZERO)*AHEAD
	if type=="outpost":
		var d=far_ore()
		if d: return d.at+d.at.direction_to(hq.at)*(d.r+9.)
	return Vector2.INF

# The deposit to take the outpost to, once the ore of the base runs out: the nearest of the others that the side has
# seen and that is not at somebody else's door.
func far_ore():
	var hq=view.hq()
	var left=0.
	for d in sim.works.deposits.list:
		if not d.dead and not d.endless and d.at.distance_to(hq.at)<HOME: left+=d.left
	if left>=LOW: return null
	var best=INF
	var pick=null
	var foes=view.starts()
	for d in sim.works.deposits.list:
		if d.dead: continue
		var far:float=d.at.distance_to(hq.at)
		if far<HOME or far>=best or not view.explored(d.at) or foes.any(func(q): return d.at.distance_to(q.pos)<far): continue
		best=far
		pick=d
	return pick
