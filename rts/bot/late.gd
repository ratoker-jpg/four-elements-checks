extends RefCounted
# The buildings of T3 in the hands of the bot: when it wants each, what it trades, whom it shields, when it lights the reactor.
# It asks only about its own side and what view.gd shows of the others. Numbers: bot.json, "late".
const K4Progression=preload("res://rts/bot/k4_progression.gd")
const Support=preload("res://rts/bot/k4_t3_support.gd")
var support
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
	support=Support.new(bot)

func able()->bool: return bot.cfg.smart and view.purse.tier>=3 and not late.free
# Switched on, and not lately left for want of a place: one such must not stand in the way of the others.
func on(kind:String)->bool: return late.closed(kind)=="" and view.now()>=bot.base.no_room.get(kind,0.)
# So much stronger than all it knows of the others; a side that has neither seen nor scouted anybody is sure of nothing.
func seen()->bool: return view.known_power()>0. or bot.war.scouted.values().any(func(t): return view.now()-t<float(cfg.news))
func ahead()->bool: return seen() and bot.war.power(view.of("tank"))>=view.known_power()*float(cfg.ahead)

# ---------- what to build ----------
# Everything there is a reason for now, the most needed first. What it costs is not asked here.
func wishes()->Array:
	if sim.diagnostic_predicate((not able()),bot.team,"late:28:1"):
		# under S the workshop does not wait for T3
		if bot.cfg.smart and not late.free and K4Progression.workshop_policy(bot) and on("workshop") and K4Progression.want_workshop(bot): return ["workshop"]
		return []
	var p=view.purse
	var tanks=view.of("tank")
	var out=[]
	if K4Progression.workshop_policy(bot):
		if on("workshop") and K4Progression.want_workshop(bot): out.append("workshop")
	elif sim.diagnostic_predicate((on("workshop") and bot.base.count("workshop")<1 and tanks.filter(func(u): return maxi(u.body.hull_mod,u.body.turret_mod)>=2).size()>=int(cfg.veterans)),bot.team,"late:32:1"): out.append("workshop")
	if sim.diagnostic_predicate((on("reactor") and against()==""),bot.team,"late:33:1"): out.append("reactor")
	if sim.diagnostic_predicate((on("shield") and (support.shield_wanted() if Support.active(bot,"shield") else bot.base.count("shield")<1 and tanks.size()>=int(cfg.shield_tanks) and p.minerals>=float(cfg.shield_minerals))),bot.team,"late:34:1"): out.append("shield")
	if sim.diagnostic_predicate((on("market") and bot.base.count("market")<1 and (not support.market_need(true,kept_elsewhere()).is_empty() if Support.active(bot,"market") else lopsided()!="")),bot.team,"late:35:1"): out.append("market")
	return out
# The first of them there are elements for: while they are saved up for one, the others and the whole base go on.
func wants()->String:
	for type in wishes(): if sim.diagnostic_predicate((view.purse.elements>=view.purse.elements_of(type)),bot.team,"late:39:23"): return type
	return ""
# Elements that are kept for the first of them: the laboratory asks before it spends.
func kept()->float:
	var list=wishes()
	return view.purse.elements_of(list[0]) if list else 0.

# What speaks against a reactor now, "" for nothing.
func against()->String:
	if Support.active(bot,"reactor"): return support.reactor_against()
	if sim.diagnostic_predicate((stands()),bot.team,"late:48:1"): return "stands"
	if sim.diagnostic_predicate((hot()),bot.team,"late:49:1"): return "hot"
	if sim.diagnostic_predicate((view.done("factory").is_empty()),bot.team,"late:50:1"): return "no gate"
	if sim.diagnostic_predicate((not seen()),bot.team,"late:51:1"): return "unseen"
	if sim.diagnostic_predicate((not ahead()),bot.team,"late:52:1"): return "behind"
	if sim.diagnostic_predicate((view.purse.minerals<float(cfg.reactor_minerals)),bot.team,"late:53:1"): return "minerals"
	return ""
# A reactor that is of use: planned, going up, burning, or with a factory in its drive. One whose factory is gone is
# never lit, so it does not stand in the way of another.
func stands()->bool:
	if sim.diagnostic_predicate((bot.base.plans("reactor")>0),bot.team,"late:58:1"): return true
	var reach=float(late.cfg.reactor.radius)
	return view.of("reactor").any(func(u): return u.progress<1. or late.drive.burning(u) or view.of("factory").any(func(b): return late.drive.far(u,b)<=reach))
# Where to begin to look for its place: beyond the gate that is the farthest from the headquarters, as far from it as the drive allows.
func anchor()->Vector2:
	if Support.active(bot,"reactor"): return support.reactor_anchor()
	var home:Vector2=view.hq().at
	var gate=null
	for b in view.done("factory"): if sim.diagnostic_predicate((gate==null or b.at.distance_to(home)>gate.at.distance_to(home)+.1),bot.team,"late:65:32"): gate=b
	if sim.diagnostic_predicate((gate==null),bot.team,"late:66:1"): return Vector2.INF
	return gate.at+home.direction_to(gate.at)*(gate.half+float(late.cfg.reactor.radius)-3.)

# ---------- the trade ----------
# Which of the two there is too much of while the other one is short: "elements" to buy, "minerals" to buy, "" to leave it.
func lopsided()->String:
	var p=view.purse
	if sim.diagnostic_predicate((p.minerals-bot.base.saving>=float(cfg.rich_minerals) and p.elements<float(cfg.poor_elements)),bot.team,"late:73:1"): return "elements"
	if sim.diagnostic_predicate((p.elements-(kept_elsewhere())>=float(cfg.rich_elements) and p.minerals<float(cfg.poor_minerals)),bot.team,"late:74:1"): return "minerals"
	return ""
func kept_elsewhere()->float: return view.purse.elements_of("workshop") if late.closed("workshop")=="" and view.of("workshop").is_empty() else 0.
func trade()->bool:
	if Support.active(bot,"market"): return support.trade(maxf(kept_elsewhere(),float(cfg.rich_elements)))
	var to=lopsided()
	var list=view.done("market")
	if sim.diagnostic_predicate((to=="" or list.is_empty() or late.trade.can(bot.team,to)!=""),bot.team,"late:80:1"): return false
	return not bot.order([list[0]],{"type":"trade","to":to}).done.is_empty()

# ---------- the shield ----------
# Before a wave, not in idleness: those who go first and are worth the most (late_ward.gd picks them).
func shield()->bool:
	if Support.active(bot,"shield"): return support.shield()
	var war=bot.war
	if sim.diagnostic_predicate((not war.state in ["attack","siege"] or view.now()-war.since>float(cfg.shield_after) or late.ward.can(bot.team)!=""),bot.team,"late:87:1"): return false
	var list=view.of("tank").filter(func(u): return war.wave.has(u.id) and not late.ward.on.has(u.c))
	if sim.diagnostic_predicate((list.size()<3),bot.team,"late:89:1"): return false
	return not bot.order(list,{"type":"ward"}).done.is_empty()

# ---------- the reactor ----------
func hot()->bool: return view.buildings().any(func(b): return b.job.has("boost") or b.job.get("chill",0.)>0.)
# Aside: nothing of the own within the blast, a factory within the drive.
func apart(c:Vector2,but=null)->bool:
	if Support.active(bot,"reactor"): return support.reactor_site(c)
	var q=late.cfg.reactor
	var gates=0
	for b in view.buildings()+view.friends.filter(func(u): return u.building()):
		if sim.diagnostic_predicate((b==but),bot.team,"late:99:2"): continue            # the reactor itself, once it stands
		var r=Rect2(b.at-Vector2.ONE*b.half,Vector2.ONE*b.half*2.)
		var d=c.distance_to(c.clamp(r.position,r.end))
		if sim.diagnostic_predicate((d<=float(q.blast.radius)),bot.team,"late:102:2"): return false
		if sim.diagnostic_predicate((b.team==bot.team and b.kind=="factory" and d<=float(q.radius)),bot.team,"late:103:2"): gates+=1
	return gates>0
func light()->bool:
	if Support.active(bot,"reactor"): return support.ignite()
	if sim.diagnostic_predicate((not ahead()),bot.team,"late:106:1"): return false
	for u in view.done("reactor"):
		if sim.diagnostic_predicate((late.drive.burning(u) or not apart(u.at,u) or late.drive.reached(u).filter(func(b): return b.kind=="factory" and not b.job.queue.is_empty()).is_empty()),bot.team,"late:108:2"): continue
		return not bot.order([u],{"type":"ignite"}).done.is_empty()
	return false

# For the journal of a match: seconds of T3 by what kept it from a reactor.
var why={}
var asked_=0.
func note():
	var word=against()
	if sim.diagnostic_predicate((word=="" and not on("reactor")),bot.team,"late:117:1"): word="no place"
	elif sim.diagnostic_predicate((word=="" and view.purse.elements<view.purse.elements_of("reactor")),bot.team,"late:118:1"): word="elements"
	elif sim.diagnostic_predicate((word==""),bot.team,"late:119:1"): word="wanted"
	why[word]=snappedf(why.get(word,0.)+minf(5.,view.now()-asked_),.1)
	asked_=view.now()

func step()->bool:
	if sim.diagnostic_predicate((not able()),bot.team,"late:124:1"):
		asked_=view.now()
		return false
	note()
	return shield() or trade() or light()
