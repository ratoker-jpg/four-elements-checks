extends RefCounted
# The buildings of T3 in the hands of the bot: when it wants each, what it trades, whom it shields, when it lights the reactor.
# It asks only about its own side and what view.gd shows of the others. Numbers: bot.json, "late".
var bot
var sim
var view
var late
var cfg:Dictionary
var warded=-1e9            # the clock of the last shield

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view
	late=sim.works.late
	cfg=bot.book.late

func able()->bool: return bot.cfg.smart and view.purse.tier>=3 and not late.free
# Switched on, and not lately left for want of a place: one such must not stand in the way of the others.
func on(kind:String)->bool: return late.closed(kind)=="" and view.now()>=bot.base.no_room.get(kind,0.)
# So much stronger than all it knows of the others; a side that has neither seen nor scouted anybody is sure of nothing.
func ahead()->bool:
	var theirs:float=view.known_power()
	if theirs<=0. and not bot.war.scouted.values().any(func(t): return view.now()-t<float(cfg.news)): return false
	return bot.war.power(view.of("tank"))>theirs*float(cfg.ahead)

# ---------- what to build ----------
# One at a time, in this order.
func wants()->String:
	if not able(): return ""
	var p=view.purse
	var tanks=view.of("tank")
	if on("workshop") and bot.base.count("workshop")<1 and tanks.filter(func(u): return maxi(u.body.hull_mod,u.body.turret_mod)>=2).size()>=int(cfg.veterans): return "workshop"
	if on("shield") and bot.base.count("shield")<1 and tanks.size()>=int(cfg.shield_tanks) and p.minerals>=float(cfg.shield_minerals): return "shield"
	if on("market") and bot.base.count("market")<1 and lopsided()!="": return "market"
	if on("reactor") and bot.base.count("reactor")<1 and ahead() and p.minerals>=float(cfg.reactor_minerals) and not hot(): return "reactor"
	return ""
# Elements that are kept for it: the laboratory asks before it spends.
func kept()->float:
	var type=wants()
	return view.purse.elements_of(type) if type!="" else 0.

# ---------- the trade ----------
# Which of the two there is too much of while the other one is short: "elements" to buy, "minerals" to buy, "" to leave it.
func lopsided()->String:
	var p=view.purse
	if p.minerals-bot.base.saving>=float(cfg.rich_minerals) and p.elements<float(cfg.poor_elements): return "elements"
	if p.elements-(kept_elsewhere())>=float(cfg.rich_elements) and p.minerals<float(cfg.poor_minerals): return "minerals"
	return ""
func kept_elsewhere()->float: return view.purse.elements_of("workshop") if late.closed("workshop")=="" and view.of("workshop").is_empty() else 0.
func trade()->bool:
	var to=lopsided()
	var list=view.done("market")
	if to=="" or list.is_empty() or late.trade.can(bot.team,to)!="": return false
	return not bot.order([list[0]],{"type":"trade","to":to}).done.is_empty()

# ---------- the shield ----------
# Before a wave, not in idleness: those who go first and are worth the most (late_ward.gd picks them).
func shield()->bool:
	var war=bot.war
	if not war.state in ["attack","siege"] or view.now()-war.since>float(cfg.shield_after) or late.ward.can(bot.team)!="": return false
	var list=view.of("tank").filter(func(u): return war.wave.has(u.id) and not late.ward.on.has(u.c))
	if list.size()<3: return false
	return not bot.order(list,{"type":"ward"}).done.is_empty()

# ---------- the reactor ----------
func hot()->bool: return view.buildings().any(func(b): return b.job.has("boost") or b.job.get("chill",0.)>0.)
# Aside: nothing of the own within the blast, a factory within the drive.
func apart(c:Vector2,but=null)->bool:
	var q=late.cfg.reactor
	var gates=0
	for b in view.buildings()+view.friends.filter(func(u): return u.building()):
		if b==but: continue            # the reactor itself, once it stands
		var r=Rect2(b.at-Vector2.ONE*b.half,Vector2.ONE*b.half*2.)
		var d=c.distance_to(c.clamp(r.position,r.end))
		if d<=float(q.blast.radius): return false
		if b.team==bot.team and b.kind in ["factory","separator"] and d<=float(q.radius): gates+=1
	return gates>0
func light()->bool:
	if not ahead(): return false
	for u in view.done("reactor"):
		if late.drive.burning(u) or not apart(u.at,u) or late.drive.reached(u).filter(func(b): return b.kind=="factory" and not b.job.queue.is_empty()).is_empty(): continue
		return not bot.order([u],{"type":"ignite"}).done.is_empty()
	return false

func step()->bool:
	if not able(): return false
	return shield() or trade() or light()
