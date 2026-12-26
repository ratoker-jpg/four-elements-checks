extends RefCounted
# The hard one looks after its wounded (brief 95, item 2): a tank below a third of its strength leaves the fight by
# itself, to the medic if there is one, else home; it comes back when it is mended. Numbers: bot.json, "care".
#  busy(id)  - on its way or with the medic: nobody else gives it orders
#  away(id)  - not to be sent on a wave; at home it still stands for the base
# Without a medic nothing mends a tank, so it stays at home as a guard. When no new tank can be had for lack of
# energy the guards go back to the line and fight to the end: standing about they only hold the energy.
# Switched off (bot.json, care.on): in the arena no way of pulling out did better than standing (reports/95_hard_bot.md).
const LOOK=.25
var bot
var sim
var view
var wait=0.
var rest={}              # id -> {"at": where it goes, "home": true when no medic took it, "since": time}
var spent={}             # id -> true: sent back as it is, not pulled out again
var hopped={}            # id -> when it last stepped back
var pulled=0             # how many times a tank was pulled out, for the checks

func _init(bot_):
	bot=bot_
	sim=bot.sim
	view=bot.view

func busy(id:int)->bool: return rest.has(id) and not rest[id].home
func away(id:int)->bool: return rest.has(id)

func share(u)->float: return u.body.hp/u.body.max_hp

func step(dt:float):
	wait-=dt
	if wait>0.: return
	wait=LOOK
	if view.home()==null: return
	var tanks=view.of("tank")
	var alive={}
	for u in tanks: alive[u.id]=u
	for id in rest.keys():
		if not alive.has(id): rest.erase(id)
	# the decisive push: everybody goes
	if bot.war.decisive():
		rest.clear()
		return
	release(alive)
	pull(tanks)

# Mended ones rejoin; with the energy full the guards go back as they are.
func release(alive:Dictionary):
	var p=view.purse
	var full:bool=p.spare()<3 and p.supply()>=p.cap()
	for id in rest.keys():
		var u=alive[id]
		if share(u)>=float(bot.cfg.care.back) or view.now()>=rest[id].get("until",INF): rest.erase(id)
		elif full and rest[id].home:
			rest.erase(id)
			spent[id]=true

# The medic that would take this one: the nearest own that is in good shape.
func medic(u,tanks:Array):
	var best=null
	var least=float(bot.cfg.care.reach)
	for m in tanks:
		if m==u or m.body.turret_type!="isida" or share(m)<.5 or rest.has(m.id): continue
		var d=m.pos().distance_to(u.pos())
		if d<least:
			least=d
			best=m
	return best

func pull(tanks:Array):
	var foes=view.foe_tanks().filter(func(f): return f.alive)
	var near=float(bot.cfg.care.near)
	for u in tanks:
		if spent.has(u.id) or share(u)>=float(bot.cfg.care.flee) or finishing(u): continue
		var threat=null
		var best=near
		for f in foes:
			var d=f.pos().distance_to(u.pos())
			if d<best:
				best=d
				threat=f
		var m=medic(u,tanks)
		if m==null and bool(bot.cfg.care.get("medic_only",false)): continue
		var hop=float(bot.cfg.care.get("hop",0.))
		if hop>0.:
			step_back(u,threat,hop)
			continue
		var at:Vector2
		if m!=null:
			# behind the medic, seen from the enemy
			var back:Vector2=(m.pos()-threat.pos()).normalized() if threat!=null else (bot.war.gather_point()-m.pos()).normalized()
			at=sim.field.settle(m.pos()+back*4.,2.5)
		else: at=bot.war.gather_point()
		var was=rest.get(u.id)
		if was==null: was={"at":at,"home":m==null,"since":view.now(),"sent":-9.}
		# already there, or on the way there: only kept out of the army
		var there:bool=u.pos().distance_to(at)<9. or (u.order.type=="move" and u.order.get("click",u.order.point).distance_to(at)<9.)
		if not there and (threat!=null or not was.home or u.order.type=="idle") and view.now()-was.sent>1.:
			if bot.order([u],{"type":"move","point":at}).done.is_empty(): continue
			was.sent=view.now()
		if not rest.has(u.id): pulled+=1
		was.at=at
		was.home=m==null
		rest[u.id]=was
		leave(u.id)

# A short step out of the fire instead of a drive: a few seconds away from the army, then it is a tank like any other.
func step_back(u,threat,far:float):
	if threat==null or rest.has(u.id) or view.now()-hopped.get(u.id,-99.)<float(bot.cfg.care.get("again",8.)): return
	var at:Vector2=sim.field.settle(u.pos()+(u.pos()-threat.pos()).normalized()*far,2.5)
	if bot.order([u],{"type":"move","point":at}).done.is_empty(): return
	pulled+=1
	hopped[u.id]=view.now()
	rest[u.id]={"at":at,"home":false,"since":view.now(),"sent":view.now(),"until":view.now()+float(bot.cfg.care.get("hold",3.))}
	leave_scouts(u.id)

# The headquarters is nearly down and this one is at it: no turning away now.
func finishing(u)->bool:
	for b in view.seen:
		if b.alive and b.building() and b.kind=="hq" and b.hp_left<b.full*.35 and u.pos().distance_to(b.at)<40.: return true
	return false

func leave(id:int):
	bot.war.wave.erase(id)
	leave_scouts(id)

func leave_scouts(id:int):
	var war=bot.war
	war.raiders.erase(id)
	war.ambush.erase(id)
	war.posts.erase(id)
	war.grab.squad.erase(id)
	if war.scout==id: war.scout=-1
