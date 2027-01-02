extends RefCounted
# The hard one does not let money lie (brief 95, item 1). Its numbers are in bot.json, the "eager" block of the
# level: they are laid over the level at the start (more orders a minute, a second builder, power plants ahead of
# need, a third factory when money piles up). Here are the things that need a hand of their own:
#  - rich and short of energy, it goes for the next level of the headquarters ahead of the plan;
#  - an empty gate is filled as soon as the pace of orders lets, not only on the factories' turn to think;
#  - spare energy drives factories and separators faster, and they slow down when the army needs the energy.
const K4Capacity=preload("res://rts/bot/k4_capacity.gd")
const TechBudget=preload("res://rts/bot/k4_tech_economy.gd")
const R2=preload("res://rts/r2.gd")
const LOOK=.2            # how often the gates are looked at
var bot
var sim
var view
var wait=0.
var paced=0.             # when the speeds were looked at last
var topped=0             # machines ordered between the turns, for the checks
var sped=0               # speed orders given

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

func step(dt:float):
	wait-=dt
	if sim.diagnostic_predicate((wait>0.),bot.team,"eager:25:1"): return
	wait=LOOK
	if sim.diagnostic_predicate((pace()),bot.team,"eager:27:1"): return
	gates()

# Rich and against the ceiling of the energy: only the next level of the headquarters lifts it, whatever the plan says.
func hurry()->bool:
	if sim.diagnostic_predicate((not bot.cfg.has("hurry")),bot.team,"eager:32:1"): return false
	var p=view.purse
	return p.minerals>=float(bot.cfg.hurry.money) and p.supply()>=p.cap()-int(bot.cfg.hurry.room)

# A gate with nothing in line: the order goes now.
func gates():
	if sim.diagnostic_predicate((not bot.may()),bot.team,"eager:38:1"): return
	# the last look is a fraction of a second old: what has fallen since is left out
	if sim.diagnostic_predicate((view.done("factory").all(func(f): return not f.job.queue.is_empty())),bot.team,"eager:40:1"): return
	if sim.diagnostic_predicate((bot.army.produce()),bot.team,"eager:41:1"): topped+=1

func pace()->bool:
	if sim.diagnostic_predicate((not bot.cfg.has("pace") or sim.clock-paced<float(bot.cfg.pace.every)),bot.team,"eager:44:1"): return false
	paced=sim.clock
	var p=view.purse
	var tech=sim.works.tech
	var list=(view.done("factory")+view.done("separator")).filter(func(b): return tech.paced(b))
	var protected:=TechBudget.reserve(bot)
	if not protected.is_empty() and p.spare()<int(protected.energy):
		for b in list:
			if int(b.job.get("pace",0))>0:
				bot.tell("k4_tech_energy_release",[b.id,p.spare(),protected])
				return set_speed(b,0)
		return false
	var cap_on:=K4Capacity.enabled(bot,"bot_capacity")
	var q:Dictionary=K4Capacity.plan(bot) if cap_on else {}
	if cap_on:
		for b in list:
			if b.kind!="separator" or int(b.job.get("pace",0))<=0: continue
			var base_rate:float=R2.speed(sim.econ,R2.level(b))
			var saved:float=base_rate*(float(tech.cfg.pace.speed[2])-float(tech.cfg.pace.speed[1]))
			if not q.backlog and q.forecast<=q.future-saved:
				bot.tell("k4_pace",["release_unneeded",b.id,q])
				return set_speed(b,0)
		if q.action=="pace" and p.spare()>=int(bot.cfg.pace.low):
			for b in list:
				if b.kind=="separator" and b.id==q.boost_id:
					bot.tell("k4_pace",["incoming_or_backlog",b.id,q])
					return set_speed(b,1)
	# the army is short of energy: back to the usual speed, one building at a time
	if sim.diagnostic_predicate((p.spare()<int(bot.cfg.pace.low)),bot.team,"eager:50:1"):
		for b in list:
			if sim.diagnostic_predicate((int(b.job.get("pace",0))>0),bot.team,"eager:52:3"): return set_speed(b,0)
		return false
	for b in list:
		if sim.diagnostic_predicate((int(b.job.get("pace",0))>0),bot.team,"eager:55:2"): continue
		if cap_on and b.kind=="separator": continue # a single owner for separator pace
		var more:int=tech.energy_at(b,1)-tech.energy_at(b,0)
		if sim.diagnostic_predicate((p.spare()-more<int(bot.cfg.pace.keep)),bot.team,"eager:57:2"): return false
		if not TechBudget.allows(bot,protected,0.,0.,more): return false
		# a faster gate is of use with money for it, a faster separator with raw in it
		if sim.diagnostic_predicate((b.kind=="factory" and (p.minerals<float(bot.cfg.pace.money) or b.job.queue.is_empty())),bot.team,"eager:59:2"): continue
		if sim.diagnostic_predicate((b.kind=="separator" and (not R2.fed(sim,b) if R2.on(sim.econ) else b.job.store<float(bot.cfg.pace.raw))),bot.team,"eager:60:2"): continue
		return set_speed(b,1)
	return false

func set_speed(b,to:int)->bool:
	if sim.diagnostic_predicate((bot.order([b],{"type":"pace","to":to}).done.is_empty()),bot.team,"eager:65:1"): return false
	sped+=1
	return true
