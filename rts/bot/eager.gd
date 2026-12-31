extends RefCounted
# The hard one does not let money lie (brief 95, item 1). Its numbers are in bot.json, the "eager" block of the
# level: they are laid over the level at the start (more orders a minute, a second builder, power plants ahead of
# need, a third factory when money piles up). Here are the things that need a hand of their own:
#  - rich and short of energy, it goes for the next level of the headquarters ahead of the plan;
#  - an empty gate is filled as soon as the pace of orders lets, not only on the factories' turn to think;
#  - spare energy drives factories and separators faster, and they slow down when the army needs the energy.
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
	if wait>0.: return
	wait=LOOK
	if pace(): return
	gates()

# Rich and against the ceiling of the energy: only the next level of the headquarters lifts it, whatever the plan says.
func hurry()->bool:
	if not bot.cfg.has("hurry"): return false
	var p=view.purse
	return p.minerals>=float(bot.cfg.hurry.money) and p.supply()>=p.cap()-int(bot.cfg.hurry.room)

# A gate with nothing in line: the order goes now.
func gates():
	if not bot.may(): return
	# the last look is a fraction of a second old: what has fallen since is left out
	if view.done("factory").all(func(f): return not f.job.queue.is_empty()): return
	if bot.army.produce(): topped+=1

func pace()->bool:
	if not bot.cfg.has("pace") or sim.clock-paced<float(bot.cfg.pace.every): return false
	paced=sim.clock
	var p=view.purse
	var tech=sim.works.tech
	var list=(view.done("factory")+view.done("separator")).filter(func(b): return tech.paced(b))
	# the army is short of energy: back to the usual speed, one building at a time
	if p.spare()<int(bot.cfg.pace.low):
		for b in list:
			if int(b.job.get("pace",0))>0: return set_speed(b,0)
		return false
	for b in list:
		if int(b.job.get("pace",0))>0: continue
		var more:int=tech.energy_at(b,1)-tech.energy_at(b,0)
		if p.spare()-more<int(bot.cfg.pace.keep): return false
		# a faster gate is of use with money for it, a faster separator with raw in it
		if b.kind=="factory" and (p.minerals<float(bot.cfg.pace.money) or b.job.queue.is_empty()): continue
		if b.kind=="separator" and (not R2.fed(sim,b) if R2.on(sim.econ) else b.job.store<float(bot.cfg.pace.raw)): continue
		return set_speed(b,1)
	return false

func set_speed(b,to:int)->bool:
	if bot.order([b],{"type":"pace","to":to}).done.is_empty(): return false
	sped+=1
	return true
