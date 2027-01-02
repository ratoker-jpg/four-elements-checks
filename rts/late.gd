extends RefCounted
# The late buildings (brief 92): the weapons workshop, the trade centre, the overdrive reactor and the shield generator.
# Each has a file of its own here below; numbers and switches: rules.json, "late"; prices: "economy".
#   works.late.step(dt)          the time of all four
#   works.late.unit_view(u)      what the card of a building tells, {} when nothing
#   works.late.event(team,what,unit)   ignited, warn, blast, traded, warded, m3: the interface makes words of them
signal event(team:int,what:String,unit)
const Economy=preload("res://rts/economy.gd")
const Trade=preload("res://rts/late_trade.gd")
const Drive=preload("res://rts/late_reactor.gd")
const Ward=preload("res://rts/late_ward.gd")
const KINDS=["workshop","market","reactor","shield"]
var sim
var cfg:Dictionary
var free:=false            # bare checks: M3 needs nothing but its level
var masters=[]             # workshops that stand, per side: asked for every tank in every step, so it is counted, not looked for
var trade
var drive
var ward

func _init(match_,on:=true):
	sim=match_
	cfg=sim.traits.rule("late")
	free=not on
	for team in sim.sides.size(): masters.append(0)
	trade=Trade.new(self)
	drive=Drive.new(self)
	ward=Ward.new(self)

func works(u)->bool: return u.alive and u.progress>=1. and not sim.purses[u.team].deficit()
func standing(team:int,kind:String)->Array: return sim.works.finished(team,kind)

# ---------- the workshop ----------
# While it stands the tanks of its side may grow to M3. What has been reached stays when it falls.
# In K4 the workshop is no longer an M3 prerequisite or a source of M-levels; the separate paid M
# system owns its own per-detail researches/installation. Legacy mode keeps the previous prerequisite.
func mastery(team:int)->bool: return Economy.workshop_perks_on(sim.econ) or free or not cfg.workshop.on or masters[team]>0
func perk_workshop_ready(team:int)->bool: return cfg.workshop.on and masters[team]>0
# works.gd tells of every finished building that comes and goes.
func came(u): if u.kind=="workshop": masters[u.team]+=1
func went(u): if u.kind=="workshop": masters[u.team]-=1
func grown(u):
	if maxi(u.body.hull_mod,u.body.turret_mod)<3: return
	for b in standing(u.team,"workshop"):
		if not sim.blind: b.body.order_done()
	event.emit(u.team,"m3",u)

# Why a building of these may not be put up at all, "" if it may.
func closed(kind:String)->String: return "Такого здания нет" if kind in KINDS and not cfg[kind].on else ""

# ---------- time ----------
func step(dt:float):
	trade.step(dt)
	drive.step(dt)
	ward.step(dt)

func unit_view(u)->Dictionary:
	if u.progress<1.: return {}
	match u.kind:
		"workshop": return {"kind":"workshop","perks":Economy.workshop_perks_on(sim.econ)} if u.team==sim.player else {}
		"market": return trade.view(u) if u.team==sim.player else {}
		"reactor": return drive.view(u)
		"shield": return ward.view(u) if u.team==sim.player else {}
	return {}

# The picture of a building that is in sight; works.gd calls it with the time it has to move by.
func animate(u):
	var b=u.body
	match u.kind:
		"workshop": b.working=true
		"market": b.working=trade.waiting[u.team].size()<int(cfg.market.charges) or b.t>0.
		"shield": b.working=u.job.get("rest",0.)<=0. and not sim.works.tech.refitting(u)
	if u.kind in KINDS: b.powered=not sim.purses[u.team].deficit() and not sim.works.tech.refitting(u)
	drive.show(u)
