extends RefCounted
# Optional Hard-bot decisions, not game rules. Every order goes through Bot.order.
# Own units/queues, player-visible current opponents and public rulebook only.

const P17Gate=preload("res://rts/bot/k4_capacity.gd")
const SRules=preload("res://rts/s_rules.gd")

static func active(bot, key:String)->bool:
	if bot.level!="hard": return false
	var q=bot.sim.econ.get("k4",{}).get("hard_t3_support",{})
	if not q is Dictionary or not q.get(key,false) is bool or not q.get(key,false): return false
	var mask=q.get("teams",[])
	if not mask is Array: return false
	if mask.is_empty(): return true
	var matched=false
	for value in mask:
		if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floorf(float(value)): return false
		if int(value)<0 or int(value)>=bot.sim.sides.size(): return false
		if int(value)==bot.team: matched=true
	return matched

var bot_ref:WeakRef
var bot:
	get: return bot_ref.get_ref() if bot_ref!=null else null
var sim
var view
var late
var cfg:Dictionary

func _init(bot_):
	bot_ref=weakref(bot_)
	sim=bot.sim
	view=bot.view
	late=sim.works.late
	cfg=bot.book.late

# No ghosts, enemy bank, hidden tanks, or opponent-specific private range buffs.
func threats(at:Vector2,reach:float)->int:
	return view.seen.filter(func(e): return e.alive and sim.visible_to(bot.team,e) and (e.combat() or e.kind=="turret") and e.pos().distance_to(at)<=reach).size()

# A completed wide refit alone is insufficient: use the native current readiness and capacity.
func shield_target_limit()->int:
	if not P17Gate.enabled(bot,"radar_t1_shield4_v1") or not SRules.lab_tiers(sim.econ) or late.ward.can(bot.team)!="": return 3
	for b in late.ward.ready(bot.team):
		if sim.works.tech.fit(b)=="shield_wide" and late.ward.tanks_of(b)>=4: return 4
	return 3

func shield_targets()->Array:
	var list=[]
	for u in view.of("tank"):
		if late.ward.on.has(u.c): continue
		var n=threats(u.pos(),float(cfg.clear.fight))
		if n<=0: continue
		var t=u.body
		var hp:float=clampf(t.hp/maxf(1.,t.max_hp),0.,1.)
		var value:float=view.purse.tank_price(t.hull_type,t.turret_type)*(1.+.12*(t.hull_mod+t.turret_mod))
		var e:float=view.purse.tank_elements(t.hull_type,t.turret_type)
		list.append({"u":u,"hp":hp,"threats":n,"value":value,"elements":e})
	# Vulnerable and exposed first, then quality/resources; do not activate for unthreatened idle units.
	list.sort_custom(func(a,b):
		if a.hp!=b.hp: return a.hp<b.hp
		if a.threats!=b.threats: return a.threats>b.threats
		if a.elements!=b.elements: return a.elements>b.elements
		if a.value!=b.value: return a.value>b.value
		return a.u.id<b.u.id)
	return list.slice(0,shield_target_limit()).map(func(q): return q.u)

func shield_wanted()->bool:
	return bot.base.count("shield")<1 and view.purse.minerals-bot.base.saving>=float(cfg.shield_minerals) and not view.purse.deficit() and not shield_targets().is_empty()

func shield()->bool:
	var why:String=late.ward.can(bot.team)
	if why!="":
		bot.tell("t3_shield",["wait",why])
		return false
	var list=shield_targets()
	if list.is_empty():
		bot.tell("t3_shield",["no_visible_threat"])
		return false
	var ids=list.map(func(u): return u.id)
	if P17Gate.enabled(bot,"radar_t1_shield4_v1") and SRules.lab_tiers(sim.econ):
		bot.tell("p17_radar_t1_shield4",["ward_target_limit",shield_target_limit(),"requested",ids])
	var result=bot.order(list,{"type":"ward"})
	bot.tell("t3_shield",["visible_threat",ids,"accepted",result.done.map(func(u): return u.id),result.reason])
	return not result.done.is_empty()

# Reactor is used only with the separately enabled, reusable game rule.
func reusable()->bool: return late.cfg.reactor.get("reusable",{}).get("on",false)==true

func productive(gates:Array)->Array:
	return gates.filter(func(b): return b.alive and b.progress>=1. and b.kind=="factory" and not b.job.queue.is_empty() and not late.drive.held(b) and not sim.works.tech.refitting(b) and b.job.phase in ["idle","make"])

func paid_work(gates:Array)->int:
	var count=0
	for b in productive(gates): count+=b.job.queue.size()
	return count

func covered_gates(c:Vector2)->Array:
	var out=[]
	for b in view.done("factory"):
		var r=Rect2(b.at-Vector2.ONE*b.half,Vector2.ONE*b.half*2.)
		if c.distance_to(c.clamp(r.position,r.end))<=float(late.cfg.reactor.radius): out.append(b)
	return out

func reactor_anchor()->Vector2:
	var gates=productive(view.done("factory"))
	gates.sort_custom(func(a,b): return a.job.queue.size()>b.job.queue.size() or (a.job.queue.size()==b.job.queue.size() and a.id<b.id))
	return gates[0].at if not gates.is_empty() else Vector2.INF

func reactor_against()->String:
	if not reusable(): return "reusable_rule_off"
	if bot.base.count("reactor")>0: return "stands"
	if view.purse.deficit(): return "energy"
	if view.purse.minerals-bot.base.saving<float(cfg.reactor_minerals): return "minerals"
	if paid_work(view.done("factory"))<2: return "no_paid_window"
	return ""

func reactor_site(c:Vector2)->bool:
	return reusable() and not covered_gates(c).is_empty()

func ignite()->bool:
	if not reusable() or view.purse.deficit(): return false
	for u in view.done("reactor"):
		var why:String=late.drive.can_ignite(u)
		if why!="":
			bot.tell("t3_reactor",["wait",u.id,why])
			continue
		var gates=late.drive.reached(u)
		var count=paid_work(gates)
		if count<2:
			bot.tell("t3_reactor",["no_paid_window",u.id,count])
			continue
		var result=bot.order([u],{"type":"ignite"})
		bot.tell("t3_reactor",["paid_window",u.id,count,productive(gates).map(func(b): return b.id),result.done.map(func(b): return b.id),result.reason])
		return not result.done.is_empty()
	return false

# Conservative market: a paid exchange must immediately make the next desired available tank affordable.
# No deal if needed energy, a productive queue slot, or the other resource is missing.
# Existing protected building minerals and an element buffer are not traded away.
func market_need(building:bool,element_reserve:float)->Dictionary:
	var p=view.purse
	if p.deficit() or bot.base.no_separator(): return {}
	var gates=view.done("factory").filter(func(b): return b.job.queue.size()<int(bot.cfg.queue) and not sim.works.tech.refitting(b) and not late.drive.held(b))
	if gates.is_empty(): return {}
	gates.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size() or (a.job.queue.size()==b.job.queue.size() and a.id<b.id))
	var list=bot.army.wanted()
	if list.is_empty(): return {}
	var k=list[0]
	if p.tank_tier(k[0],k[1])>p.tier or sim.works.tech.closed_kit(bot.team,k[0],k[1])!="" or p.no_energy(p.energy_of(k[0]))!="": return {}
	var build_cost:float=p.price("market") if building else 0.
	var build_e:float=p.elements_of("market") if building else 0.
	if building and p.no_energy(p.energy_of("market")+p.energy_of(k[0]))!="": return {}
	var m:float=p.minerals-bot.base.saving-build_cost
	var e:float=p.elements-build_e
	var offer:Dictionary=sim.works.produce.tank_offer(gates[0],k[0],k[1])
	var buy:Dictionary=late.trade.deal("elements")
	var sell:Dictionary=late.trade.deal("minerals")
	var to=""
	if e<offer.elements and e+float(buy.elements)>=offer.elements and m-float(buy.minerals)>=offer.minerals:
		if not building or p.minerals-bot.base.saving>=float(cfg.rich_minerals)+build_cost: to="elements"
	elif m<offer.minerals and m+float(sell.minerals)>=offer.minerals and e-float(sell.elements)>=maxf(float(offer.elements),element_reserve):
		# Do not erect a costly market merely to sell one cheap lot of elements for minerals.
		if not building: to="minerals"
	if to=="": return {}
	return {"to":to,"tank":k[0]+"/"+k[1],"factory":gates[0].id,"minerals":offer.minerals,"elements":offer.elements}

func trade(element_reserve:float)->bool:
	var list=view.done("market")
	if list.is_empty(): return false
	var need=market_need(false,element_reserve)
	if need.is_empty():
		bot.tell("t3_market",["no_immediate_need"])
		return false
	var why:String=late.trade.can(bot.team,need.to)
	if why!="":
		bot.tell("t3_market",["wait",need,why])
		return false
	var before=[view.purse.minerals,view.purse.elements]
	var result=bot.order([list[0]],{"type":"trade","to":need.to})
	bot.tell("t3_market",["unblocks_tank",need,before,[view.purse.minerals,view.purse.elements],result.done.map(func(u): return u.id),result.reason])
	return not result.done.is_empty()
