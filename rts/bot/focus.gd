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
	wait-=dt
	if wait>0.: return
	wait=float(bot.cfg.focus.every)
	var foes=view.foe_tanks().filter(func(f): return f.alive)
	if foes.is_empty() or not bot.may(): return
	# only those fighting or standing: a drive without fighting is meant (falling back, the scout, the ambush)
	var guns=view.of("tank").filter(func(u): return u.body.turret_type!="isida" and u.order.type in ["attack_move","idle","attack"] and u.id!=bot.war.scout and not bot.war.ambush.has(u.id))
	var reach=float(bot.cfg.focus.reach)
	var best=null
	var best_list=[]
	var least=INF
	for f in foes:
		var list=guns.filter(func(u): return u.pos().distance_to(f.pos())<=u.body.weapon_range*reach)
		var turn=float(bot.cfg.focus.get("turn",0.))
		if turn>0.: list=list.filter(func(u): return lag(u,f)<=turn or u.order.type=="attack" and u.order.target==f)
		var over=float(bot.cfg.focus.get("overkill",0.))
		if over>0.:
			list.sort_custom(func(a,b): return lag(a,f)<lag(b,f) or lag(a,f)==lag(b,f) and a.id<b.id)
			var sum=0.
			var few=[]
			for u in list:
				if few.size()>=int(bot.cfg.focus.least) and sum>=f.body.hp*over: break
				few.append(u)
				sum+=u.body.damage
			list=few
		if list.size()<int(bot.cfg.focus.least): continue
		# the one that falls soonest under those who can shoot it; who is already aimed at stays a little ahead
		var score:float=f.body.hp/list.size()
		if list.any(func(u): return aimed.get(u.id,-1)==f.id): score*=float(bot.cfg.focus.keep)
		if score<least:
			least=score
			best=f
			best_list=list
	if best==null: return
	var fresh=best_list.filter(func(u): return not (u.order.type=="attack" and u.order.target==best))
	if fresh.is_empty(): return
	# those who were driving or fighting on the way take the road up again afterwards
	var back={}
	for u in fresh:
		var o=u.order
		var goal=null
		if o.type=="attack_move": goal=o.get("click",o.point)
		elif o.type=="attack" and u.queue: goal=u.queue[0].get("click",u.queue[0].get("point"))
		if goal!=null:
			if not back.has(goal): back[goal]=[]
			back[goal].append(u)
	if bot.order(fresh,{"type":"attack","target":best}).done.is_empty(): return
	volleys+=1
	for u in fresh: aimed[u.id]=best.id
	for goal in back: bot.order(back[goal],{"type":"attack_move","point":goal},true)

# Seconds before this gun could shoot that one: its loading or its turret, whichever is longer.
func lag(u,f)->float:
	var t=u.body
	var way:float=t.rotation.y+t.turret.rotation.y
	var turn:float=absf(Vector2(-sin(way),-cos(way)).angle_to(f.pos()-u.pos()))/t.gun.turret_turn_speed
	return maxf(t.time_to_ready(),turn)
