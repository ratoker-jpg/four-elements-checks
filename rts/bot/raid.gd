extends RefCounted
# The hard one goes for the workers (brief 95, item 4): as a wave leaves, two pairs of fast machines go round to the
# ore of the enemy and shoot the harvesters they find; they turn home from stronger guards. And its own harvesters
# leave a place before the first shot, not after it. Numbers: bot.json, "raid".
# Switched off (raid.on): against the medium one the pairs got there and still killed no harvester (reports/95_hard_bot.md).
var bot
var sim
var view
var wait=0.
var pairs=[]             # {"ids": [..], "to": point, "until": time, "i": which place of ore}
var seen_waves=0
var hidden={}            # harvester id -> time it was last in danger
var sent=0               # pairs sent, and harvesters called away, for the checks
var called=0

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

func step(dt:float):
	wait-=dt
	if wait>0.: return
	wait=float(bot.cfg.raid.every)
	if view.home()==null: return
	guard()
	lead()
	if bot.war.waves>seen_waves:
		seen_waves=bot.war.waves
		send()

# ---------- own harvesters ----------
func guard():
	var foes=view.foe_tanks().filter(func(f): return f.alive)
	var now=view.now()
	for u in view.of("harvester"):
		var close=foes.any(func(f): return f.pos().distance_to(u.pos())<float(bot.cfg.raid.fear))
		if close:
			if not hidden.has(u.id):
				var home:Vector2=view.home().at+view.home().get_meta("front")*14.
				if u.pos().distance_to(home)<12. or bot.order([u],{"type":"move","point":sim.field.settle(home,2.5)}).done.is_empty(): continue
				called+=1
			hidden[u.id]=now
		elif hidden.has(u.id) and now-hidden[u.id]>float(bot.cfg.raid.calm):
			if not bot.order([u],{"type":"gather"}).done.is_empty(): hidden.erase(u.id)

# ---------- the pairs ----------
# The places of ore by the starts of the rivals, the nearest to each start first; the map marks them for everybody.
func places()->Array:
	var out=[]
	var home:Vector2=view.home().at
	for s in bot.war.rivals():
		var list=sim.works.deposits.list.filter(func(d): return not d.endless and d.at.distance_to(s.pos)<float(bot.cfg.raid.around))
		list.sort_custom(func(a,b): return a.at.distance_squared_to(s.pos)<b.at.distance_squared_to(s.pos))
		for d in list: out.append(d.at+d.at.direction_to(home)*(d.r+4.))
	# where a harvester was seen lately comes before any of them
	for g in view.ghosts.values():
		if g.kind=="harvester" and view.now()-g.time<30.: out.push_front(g.pos)
	return out

func send():
	var war=bot.war
	var spots=places()
	# nobody leaves a base that is being fought over, and no half-dead machine is sent that far
	if spots.is_empty() or not war.threats().is_empty(): return
	var fast=view.of("tank").filter(func(u): return u.body.hull_type in ["wasp","hornet"] and u.body.turret_type!="isida" and u.body.hp>u.body.max_hp*.7 and u.id!=war.scout and not war.raiders.has(u.id))
	var left=int(bot.cfg.raid.pairs)-pairs.size()
	# the wave keeps most of its strength
	var spare=int((view.of("tank").size()-war.raiders.size())*float(bot.cfg.raid.share))
	for i in mini(left,mini(fast.size(),spare)/2):
		var two=[fast[i*2],fast[i*2+1]]
		var to:Vector2=spots[i%spots.size()]
		var via=bot.cover.round_(two[0].pos(),to)
		if via==null: return
		# they drive, shooting on the go: stopping to fight on the way they never got there
		if via.is_finite():
			if not war.drive(two,"move",via): return
			bot.order(two,{"type":"move","point":sim.field.settle(to,2.5)},true)
		elif not war.drive(two,"move",to): return
		var until=view.now()+float(bot.cfg.raid.time)
		for u in two:
			war.raiders[u.id]=until
			war.wave.erase(u.id)
			war.ambush.erase(u.id)
		pairs.append({"ids":[two[0].id,two[1].id],"to":to,"until":until,"i":i})
		sent+=1

func lead():
	var war=bot.war
	var tanks=view.of("tank")
	for q in pairs.duplicate():
		var two=tanks.filter(func(u): return u.id in q.ids)
		if two.is_empty() or view.now()>q.until or war.decisive():
			home(q,two)
			continue
		var at:Vector2=two[0].pos()
		var foes=view.foe_tanks().filter(func(f): return f.alive and f.pos().distance_to(at)<float(bot.cfg.raid.watch))
		# near the own base they only drive out: the fight there is not theirs
		if at.distance_to(view.home().at)>60. and war.power(foes)>war.power(two)*float(bot.cfg.raid.odds):
			home(q,two)
			continue
		var prey=view.seen.filter(func(e): return e.alive and e.kind=="harvester" and e.pos().distance_to(at)<float(bot.cfg.raid.watch))
		if prey:
			prey.sort_custom(func(a,b): return a.pos().distance_squared_to(at)<b.pos().distance_squared_to(at))
			var list=two.filter(func(u): return not (u.order.type=="attack" and u.order.target==prey[0]))
			if list: bot.order(list,{"type":"attack","target":prey[0]})
			continue
		# nothing here: on to the next place of ore
		if two.all(func(u): return u.order.type=="idle"):
			var spots=places()
			if spots.is_empty(): continue
			q.i+=2
			q.to=spots[q.i%spots.size()]
			war.drive(two,"move",q.to)

func home(q:Dictionary,two:Array):
	if two and not bot.war.drive(two,"move",bot.war.gather_point()): return
	for id in q.ids: bot.war.raiders.erase(id)
	pairs.erase(q)
