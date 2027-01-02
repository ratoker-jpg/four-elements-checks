extends RefCounted
# Optional independent factory tiers. No change to HQ tier, part research, or live tank experience.
const Economy=preload("res://rts/economy.gd")

static func on(econ:Dictionary)->bool: return bool(econ.get("k4",{}).get("factory_levels",{}).get("on",false))
static func level(b)->int: return int(b.job.get("level",1))
static func upgrading(b)->bool: return b.job.get("refit")!=null and b.job.refit.id=="factory_level"

static func quote(sim,b)->Dictionary:
	return sim.econ.k4.factory_levels.upgrade.get(str(level(b)+1),{})

static func can_make(b,need:int)->String:
	if b==null: return ""
	if b.progress<1.: return "Ещё строится"
	if upgrading(b): return "Завод улучшается"
	if level(b)<need: return "Нужен завод T%d"%need
	return ""

# The empty-queue rule is intentional: no queued or half-assembled tank is lost or silently moved.
static func refusal(sim,b)->String:
	if not on(sim.econ) or b.kind!="factory": return "Улучшение завода выключено"
	if not b.alive or b.progress<1.: return "Ещё строится"
	if b.job.get("refit")!=null: return "Завод уже перестраивается"
	var n=level(b)+1
	if n>3: return "Это уже T3"
	if n>Economy.top(sim.econ): return Economy.LATER
	var p=sim.purses[b.team]
	if p.tier<n: return "Нужен T%d"%n
	if not b.job.queue.is_empty() or b.job.phase!="idle": return "Сначала закончите очередь"
	var q=quote(sim,b)
	if q.is_empty() or not is_finite(float(q.minerals)) or not is_finite(float(q.elements)) or not is_finite(float(q.time)) or float(q.minerals)<0. or float(q.elements)<0. or float(q.time)<=0.: return "Неверная цена или время улучшения"
	return p.shortage(float(q.minerals),float(q.elements))

static func order_level(sim,b)->String:
	var why=refusal(sim,b)
	if why!="": return why
	var q=quote(sim,b)
	var p=sim.purses[b.team]
	if not p.pay(float(q.minerals),float(q.elements)): return p.shortage(float(q.minerals),float(q.elements))
	b.job.refit={"id":"factory_level","level":level(b)+1,"left":float(q.time),"time":float(q.time),"minerals":float(q.minerals),"elements":float(q.elements)}
	if "diagnostic_full" in sim and sim.diagnostic_full.is_valid(): sim.diagnostic_event("k4_refit_enqueued",b.team,"FactoryLevels.order_level",{"building":b.id,"kind":b.kind,"refit":b.job.refit})
	return ""
