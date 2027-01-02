extends RefCounted
# Help for the side that has fallen behind (brief 94). Every few seconds it is reckoned what each side is worth in all;
# a side long below a share of the richest living enemy learns faster, may raise its tanks one level higher than its
# tier allows and, at the last step, puts them together faster. None of it is shown to the player: `log` is for the
# journal of the match. A "part" of the match: step(dt). Numbers: rules.json, "comeback"; "on": false switches it off.
const Traits=preload("res://rts/traits.gd")
const R2=preload("res://rts/r2.gd")
var sim
var cfg:Dictionary
var on:=false            # off on bare ground: a check switches it on by hand
var level=[]             # per side: the step of help it stands on, 0 none
var share=[]             # per side: its worth against the richest living enemy, as last reckoned
var log=[]               # [second, side, step, share] at every change of a step
var recruits=[]          # per side: tanks that left the factory with experience, for the journal
var below=[]             # per side, per step: since when the share is under its line, INF while it is not
var above=[]             # per side, per step: since when it is clear over that line
var next_=0.

func _init(match_):
	sim=match_
	cfg=Traits.rule("comeback")
	on=cfg.on and sim.mode!="bare"
	for team in sim.sides.size():
		level.append(0)
		share.append(1.)
		recruits.append(0)
		below.append(cfg.steps.map(func(_q): return INF))
		above.append(cfg.steps.map(func(_q): return INF))

# ---------- what a side is worth ----------
# Everything in minerals.
func money(minerals:float,elements:float)->float: return minerals+elements*float(cfg.element)

# The rows of the table before their weights.
func parts_of(team:int)->Dictionary:
	var purse=sim.purses[team]
	var econ=sim.econ
	var tech=sim.works.tech
	var out={"tank":0.,"worker":0.,"building":0.,"research":0.,"hand":0.,"mined":0.}
	var queued=0.
	var floor_:=float(cfg.hp_floor)
	for u in sim.units_of(team):
		if not u.alive: continue
		if u.combat():
			var t=u.body
			var grade:float=(float(cfg.levels[t.hull_mod])+float(cfg.levels[t.turret_mod]))*.5
			out.tank+=(purse.tank_price(t.hull_type,t.turret_type)+money(0.,purse.tank_elements(t.hull_type,t.turret_type)))*(floor_+(1.-floor_)*clampf(t.hp/t.max_hp,0.,1.))*grade
		elif u.worker(): out.worker+=purse.price(u.kind)
		else:
			var price=float(u.job.get("cost",econ.price.get(u.kind,0.)))      # a turret with its second gun cost more
			price+=money(0.,float(u.job.get("elements",0.)))                   # and what was paid in elements
			var refit=u.job.get("refit")
			if refit!=null and refit.has("minerals"): price+=money(refit.minerals,refit.elements)
			elif u.job.get("fit","")!="" or refit!=null: price+=money(float(tech.cfg.pair.refit.minerals),float(tech.cfg.pair.refit.get("elements",0)))
			out.building+=price*clampf(u.hp_left/u.full if u.progress>=1. else u.progress,0.,1.)
			# paid for and not done yet: a study is research already, a machine is still money in hand
			for q in u.job.get("queue",[]):
				if q.has("study"): out.research+=money(q.cost,q.elements)
				else: queued+=q.cost
	for t in range(2,purse.tier+1):
		var r=econ.tier.research[str(t)]
		out.research+=money(float(r.minerals),float(r.elements))
	var now_=sim.works.research[team]
	if now_!=null: out.research+=money(now_.minerals,now_.elements)
	for id in tech.sides[team].done: out.research+=money(float(tech.book[id].price.minerals),float(tech.book[id].price.elements))
	out.hand=minf(money(purse.minerals,purse.elements)+queued,float(cfg.hand_cap))
	var c=econ.cycle
	out.mined=purse.mined*(R2.raw_value(econ,float(cfg.element)) if R2.on(econ) else money(float(c.minerals),float(c.elements))/float(c.raw))
	return out

func worth(team:int)->float:
	var rows=parts_of(team)
	var sum=0.
	for k in rows: sum+=rows[k]*float(cfg.weights[k])
	return sum

# ---------- the steps ----------
# Each side against the richest living enemy alone: allies are not added up, or one against two would always be helped.
func weigh():
	var all=range(sim.sides.size()).map(func(n): return 0. if sim.out(n) else worth(n))
	var now_:float=sim.clock
	for team in sim.sides.size():
		if sim.out(team):
			level[team]=0
			continue
		var best=0.
		for n in sim.sides.size():
			if sim.hostile(team,n): best=maxf(best,all[n])
		share[team]=all[team]/best if best>0. else 1.
		for i in cfg.steps.size():
			var line=float(cfg.steps[i].below)
			below[team][i]=minf(below[team][i],now_) if share[team]<line else INF
			above[team][i]=minf(above[team][i],now_) if share[team]>=line+float(cfg.back) else INF
		if now_<float(cfg.start): continue
		var to:int=level[team]
		for i in range(to,cfg.steps.size()):
			if now_-below[team][i]>=float(cfg.up)-.5: to=i+1      # half a second: the clock is a sum of small steps
		while to>0 and now_-above[team][to-1]>=float(cfg.down)-.5: to-=1
		if to==level[team]: continue
		level[team]=to
		log.append([snappedf(now_,.1),team,to,snappedf(share[team],.01)])
		print("comeback: side ",team," step ",to," at ",int(now_)," s, share ",snappedf(share[team],.01))

func step(_dt:float):
	if not on or sim.clock<next_: return
	next_+=float(cfg.every)
	weigh()

# ---------- what the help gives ----------
# The share of experience for new harm and mending.
func boost(team:int)->float: return 1.+float(cfg.steps[level[team]-1].xp) if level[team] else 1.
# Levels of a part over what the tier allows.
func extra_mod(team:int)->int: return int(cfg.mod_extra) if level[team] else 0
# A tank new from the factory of a side far behind has this much experience (rules "recruit", off by default), 0: none.
# Only while the share is under the line of that step right now: a step is left slowly, but recruits stop at once.
func recruit(team:int)->float:
	var r:Dictionary=cfg.recruit
	if not on or not r.on or level[team]<int(r.step) or share[team]>=float(cfg.steps[int(r.step)-1].below): return 0.
	return float(r.xp)
# Called for every tank the factory lets out. Raised up to it, never added: what the factory gave itself counts in.
# Where the level of the side leaves no room, nothing is given.
func welcome(u):
	var xp=recruit(u.team)
	if xp<=u.xp or sim.works.room(u)<=0: return
	u.xp=xp
	recruits[u.team]+=1
# How much faster the factory puts a tank together: at the last step only.
func haste(team:int)->float: return 1./(1.-float(cfg.haste)) if level[team]==cfg.steps.size() else 1.
