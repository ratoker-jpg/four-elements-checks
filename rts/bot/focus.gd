extends RefCounted
# The hard one gathers its fire (brief 95, item 3): the tanks that can reach it all shoot the enemy that is nearest
# to falling. One order for the group, and no oftener than a person could. A tank is never sent after the target:
# only those take it that have it in reach where they stand, and what they were doing is queued behind.
# Numbers: bot.json, "focus".
var bot
var sim
var view
var wait=0.
var aimed={}             # id of the tank -> id of the enemy it was told to shoot
var volleys=0            # focus orders given, for the checks

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

func step(dt:float):
	# An explicit HQ assault may not be turned back into ordinary focus volleys.
	if sim.diagnostic_predicate((bot.war.finish_target!=null),bot.team,"focus:20:1"): return
	wait-=dt
	if sim.diagnostic_predicate((wait>0.),bot.team,"focus:22:1"): return
	wait=float(bot.cfg.focus.every)
	if sim.diagnostic_predicate((aimed),bot.team,"focus:24:1"):
		var mine:Dictionary=view.mine()
		for id in aimed.keys(): if sim.diagnostic_predicate((not mine.has(id)),bot.team,"focus:26:26"): aimed.erase(id)
	var foes=view.foe_tanks().filter(func(f): return f.alive)
	if sim.diagnostic_predicate((foes.is_empty() or not bot.may()),bot.team,"focus:28:1"): return
	# only those fighting or standing: a drive without fighting is meant (falling back, the scout, the ambush)
	var guns=view.of("tank").filter(func(u): return u.body.turret_type!="isida" and u.order.type in ["attack_move","idle","attack"] and u.id!=bot.war.scout and not bot.war.ambush.has(u.id))
	var reach=float(bot.cfg.focus.reach)
	var best=null
	var best_list=[]
	var least=INF
	for f in foes:
		var list=guns.filter(func(u): return u.pos().distance_to(f.pos())<=u.body.weapon_range*reach)
		if sim.diagnostic_predicate((list.size()<int(bot.cfg.focus.least)),bot.team,"focus:37:2"): continue
		# the one that falls soonest under those who can shoot it; who is already aimed at stays a little ahead
		var score:float=f.body.hp/list.size()
		if sim.diagnostic_predicate((list.any(func(u): return aimed.get(u.id,-1)==f.id)),bot.team,"focus:40:2"): score*=float(bot.cfg.focus.keep)
		if sim.diagnostic_predicate((score<least),bot.team,"focus:41:2"):
			least=score
			best=f
			best_list=list
	if sim.diagnostic_predicate((best==null),bot.team,"focus:45:1"): return
	if sim.diagnostic_full.is_valid(): sim.diagnostic_event("focus_selection",bot.team,"Focus.step",{"target":best.id,"score":least,"guns":best_list.map(func(u): return u.id)})
	var fresh=best_list.filter(func(u): return not (u.order.type=="attack" and u.order.target==best))
	if sim.diagnostic_predicate((fresh.is_empty()),bot.team,"focus:47:1"): return
	# those who were driving or fighting on the way take the road up again afterwards
	var back={}
	for u in fresh:
		var o=u.order
		var goal=null
		if sim.diagnostic_predicate((o.type=="attack_move"),bot.team,"focus:53:2"): goal=o.get("click",o.point)
		elif sim.diagnostic_predicate((o.type=="attack" and u.queue),bot.team,"focus:54:2"): goal=u.queue[0].get("click",u.queue[0].get("point"))
		if sim.diagnostic_predicate((goal!=null),bot.team,"focus:55:2"):
			if sim.diagnostic_predicate((not back.has(goal)),bot.team,"focus:56:3"): back[goal]=[]
			back[goal].append(u)
	if sim.diagnostic_predicate((bot.order(fresh,{"type":"attack","target":best}).done.is_empty()),bot.team,"focus:58:1"): return
	volleys+=1
	for u in fresh: aimed[u.id]=best.id
	for goal in back: bot.order(back[goal],{"type":"attack_move","point":goal},true)
