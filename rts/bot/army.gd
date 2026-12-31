extends RefCounted
# The factories: what to assemble, where the new machines gather, and the levels earned in battle.
var bot
var sim
var view
var upgraded=0.
var ordered=-99.
# what to make: study.gd, as far as it is open

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

# The role furthest behind its share; a support machine only when there is somebody to heal.
func wanted()->Array:
	var have={}
	var total=0
	for u in view.of("tank"):
		have[u.type()]=have.get(u.type(),0)+1
		total+=1
	for f in view.done("factory"):
		for q in f.job.queue:
			if q.has("kind"): continue        # a worker stands in the same line
			var key=q.hull+"/"+q.gun
			have[key]=have.get(key,0)+1
			total+=1
	var list=[]
	for k in bot.study.mix():
		if k[1]=="isida" and total<5: continue
		list.append([k[2]*(total+1)-have.get(k[0]+"/"+k[1],0),k])
	list.sort_custom(func(a,b): return a[0]>b[0])
	return list.map(func(q): return q[1])

func produce()->bool:
	var p=view.purse
	var gather=bot.war.gather_point()
	for f in view.done("factory"):
		if f.job.rally.distance_to(gather)>1.: return not bot.order([f],{"type":"rally","point":gather}).done.is_empty()
	# the easy one leaves its gates standing between machines, as a beginner does
	if p.deficit() or view.now()-ordered<float(bot.cfg.pause):
		if p.deficit(): bot.tell("make",["deficit"])
		return false
	var list=view.done("factory").filter(func(u): return u.job.queue.size()<int(bot.cfg.queue))
	if list.is_empty():
		bot.tell("make",["no_gate" if view.done("factory").is_empty() else "queue"])
		return false
	list.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
	# with a few machines at home the next building or research may be saved for
	var reserve=bot.base.saving if view.of("tank").size()>=3 or bot.base.lost_separator() else 0.
	var kinds=wanted()
	for i in kinds.size():
		var k=kinds[i]
		if view.of("tank").size()>=4 and p.spare()-p.energy_of(k[0])<bot.base.energy_hold:
			bot.tell("make",["energy",k[0],k[1]])
			return false
		# parts that cost elements: with an army at home the elements of the next level are not spent on them
		var el:float=p.tank_elements(k[0],k[1])
		if el>0. and view.of("tank").size()>=6 and p.tier<bot.tier_target() and sim.works.research[bot.team]==null and p.elements-el<float(sim.econ.tier.research[str(p.tier+1)].elements): continue
		if sim.works.produce.can_tank(bot.team,k[0],k[1],list[0])=="":
			var cost:float=sim.works.produce.tank_offer(list[0],k[0],k[1]).minerals
			if p.minerals-cost<reserve:
				bot.tell("make",["reserve",k[0],k[1],cost,reserve])
				return false
			ordered=view.now()
			var done:bool=not bot.order([list[0]],{"type":"produce","hull":k[0],"gun":k[1]}).done.is_empty()
			bot.tell("make",["order" if done else "wait",k[0],k[1]])
			return done
		# short of money: wait for the one that is needed, unless plenty lies about
		var price:float=sim.works.produce.tank_offer(list[0],k[0],k[1]).minerals
		if p.minerals<price and p.minerals<60.:
			bot.tell("make",["short",k[0],k[1],price])
			return false
	bot.tell("make",["cant"])
	return false

func upgrades()->bool:
	if view.now()-upgraded<float(bot.cfg.upgrade_every): return false
	# one machine at a time: a new model is built on the spot, several at once would stall the frame
	for u in view.of("tank"):
		if sim.works.pending(u)<=0: continue
		var gun=u.body.turret_mod<=u.body.hull_mod and u.body.turret_mod<3
		upgraded=view.now()
		return not bot.order([u],{"type":"upgrade","part":"gun" if gun else "hull"}).done.is_empty()
	return false
