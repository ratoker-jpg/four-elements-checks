extends RefCounted
# The one door for orders. A player and a bot both come through issue().
signal issued(team,units,order,queued)
const Formation=preload("res://rts/formation.gd")
const R2=preload("res://rts/r2.gd")
const FactoryLevels=preload("res://rts/factory_levels.gd")
const PaidMods=preload("res://rts/paid_mods.gd")
const SRules=preload("res://rts/s_rules.gd")
const TYPES=["move","attack_move","attack","stop","hold","patrol","gather","return_cargo","build","rally","produce","train","research","cancel","upgrade","demolish","fell","study","modification","pace","refit","trade","ignite","ward","factory_level"]
const CAN={
	"tank":["move","attack_move","attack","stop","hold","patrol","upgrade","fell","ward"],
	"builder":["move","stop","hold","patrol","build"],
	"harvester":["move","stop","hold","patrol","gather","return_cargo"],
	"hq":["rally","research","cancel"],
	"factory":["rally","produce","train","cancel","demolish","modification","pace","refit"],
	"laboratory":["study","cancel","demolish","pace","refit"],
	"workshop":["cancel","demolish"],
	"market":["trade","cancel","demolish","pace"],
	"reactor":["ignite","cancel","demolish","refit"],
	"shield":["ward","cancel","demolish","pace","refit"],
	"separator":["cancel","demolish","pace","refit"],
	"powerplant":["cancel","demolish"],
	"turret":["upgrade","cancel","demolish","pace","refit"],
	"radar":["cancel","demolish","pace","refit"],
	"outpost":["cancel","demolish","refit"],
}
const POINT=["move","attack_move","patrol"]
var sim
var diagnostic_serial=0

func _init(match_):
	sim=match_

func can(kind:String,type:String)->bool:
	# Profile S: workers are ordered at the headquarters and the outposts, each with a point of gathering of its own
	if SRules.local_workers(sim.econ):
		if type=="train": return kind=="hq" or kind=="outpost"
		if type=="rally" and kind=="outpost": return true
	return type in CAN.get(kind,[]) or (kind=="separator" and type=="modification" and R2.on(sim.econ)) or (kind=="factory" and type=="factory_level" and FactoryLevels.on(sim.econ)) or (kind=="tank" and type=="cancel" and PaidMods.on(sim.econ))

# order: {"type":..., "point":Vector2, "target":unit, "what":building or worker, "cell":Vector2i, "yaw":deg,
# "hull":..,"gun":..,"part":"hull"|"gun"}.
# For the laboratory and what comes of it: {"what":study}, {"to":number}, reports/59_contract.md. Returns {"done":[units], "reason":"why somebody refused"}.
func issue(team:int,list:Array,order:Dictionary,queued:=false)->Dictionary:
	if not sim.diagnostic_full.is_valid(): return issue_actual(team,list,order,queued)
	diagnostic_serial+=1
	var previous=sim.diagnostic_order_id
	sim.diagnostic_order_id=diagnostic_serial
	sim.diagnostic_event("engine_order_request",team,"Orders.issue",{"requested":list.map(func(u): return sim.diagnostic_ref(u)),"command":sim.diagnostic_command(order),"queued":queued,"actor":sim.diagnostic_actor,"own_before":list.filter(func(u): return u.team==team).map(func(u): return sim.diagnostic_order_state(u))})
	var result=issue_actual(team,list,order,queued)
	sim.diagnostic_event("engine_order_result",team,"Orders.issue",{"done":result.done.map(func(u): return sim.diagnostic_ref(u)),"reason":result.reason,"requested":list.map(func(u): return sim.diagnostic_ref(u)),"command":sim.diagnostic_command(order),"own_after":result.done.filter(func(u): return u.team==team).map(func(u): return sim.diagnostic_order_state(u))})
	sim.diagnostic_order_id=previous
	return result

func issue_actual(team:int,list:Array,order:Dictionary,queued:=false)->Dictionary:
	var type:String=order.get("type","")
	var result={"done":[],"reason":""}
	if not type in TYPES:
		result.reason="Неизвестный приказ"
		return result
	if sim.out(team):
		result.reason="Штаб снесён: эта сторона выбыла"
		return result
	var mine=[]
	for u in list:
		if not u.alive:
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_refused",team,"Orders.issue",{"unit":sim.diagnostic_ref(u),"reason":"unit_not_alive"})
			continue
		if u.team!=team:
			result.reason="Чужими не командуют"
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_refused",team,"Orders.issue",{"unit":sim.diagnostic_ref(u),"reason":result.reason})
			continue
		var t=type
		# workers have no guns: "attack-move" is just a drive for them
		if t=="attack_move" and u.worker(): t="move"
		if not can(u.kind,t):
			if not result.reason: result.reason="Этот приказ здесь не работает"
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_refused",team,"Orders.issue",{"unit":sim.diagnostic_ref(u),"reason":"Этот приказ здесь не работает"})
			continue
		mine.append(u)
	if mine.is_empty(): return result
	if type=="attack":
		var target=order.get("target")
		if target==null or not target.alive or not sim.hostile(team,target.team):
			result.reason="Нужна цель противника"
			return result
		if not sim.visible_to(team,target):
			result.reason="Цель не видно"
			return result
	if type=="fell":
		var i:int=sim.woods.at(order.point) if order.has("point") else -1
		if i<0:
			result.reason="Здесь нет дерева"
			return result
		order=order.merged({"tree":i,"point":sim.woods.list[i].at},true)
	if type in ["build","rally","produce","train","research","cancel","upgrade","demolish","gather","return_cargo","study","modification","pace","refit","trade","ignite","ward","factory_level"]:
		return work(team,mine,order,queued,result)
	if type in POINT and not order.has("point"):
		result.reason="Не указана точка"
		return result
	var cfg=sim.book.move
	var places=[]
	var pace=INF
	var pack={}          # what drill.gd reckons once for the whole group
	if type in POINT:
		var from=[]
		for u in mine:
			from.append(last_point(u) if queued and not u.idle() else u.pos())
			pace=minf(pace,u.m.top)
		places=Formation.places(sim.field,mine.map(func(u): return u.m),from,order.point,cfg)
	for i in mine.size():
		var u=mine[i]
		var o={"type":type}
		if order.get("stay",false): o.stay=true      # it waits where it is sent, whatever happens near (an ambush)
		if type=="attack_move" and u.worker(): o.type="move"
		if type in POINT:
			o.point=places[i]
			o.click=order.point          # where the player pointed: marks draw one line for the group
			o.arrive=cfg.single_arrive if mine.size()==1 else cfg.arrive
			o.pace=pace
			o.group=mine
			o.pack=pack
		if type=="attack": o.merge({"target":order.target,"seen":order.target.pos()})
		if type=="fell": o.merge({"tree":order.tree,"point":order.point})
		if queued and not u.idle():
			if u.queue.size()>=int(cfg.queue):
				result.reason="Очередь приказов полна"
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_refused",team,"Orders.issue",{"unit":u.id,"reason":result.reason})
				continue
			u.queue.append(o)
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_queued",u.team,"Orders.issue",{"unit":u.id,"command":sim.diagnostic_command(o),"index":u.queue.size()-1})
		else:
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_queue_cleared",u.team,"Orders.issue",{"unit":u.id,"commands":u.queue.map(func(q): return sim.diagnostic_command(q)),"reason":"replaced_by_nonqueued_order"})
			u.queue.clear()
			sim.drill.start(u,o)
		result.done.append(u)
	if result.done: issued.emit(team,result.done,order,queued)
	return result

func last_point(u)->Vector2:
	var list=[u.order]+u.queue
	for i in range(list.size()-1,-1,-1):
		if list[i].has("point"): return list[i].point
	return u.pos()

# ---------- work: one order, one doer ----------
func work(team:int,mine:Array,order:Dictionary,queued:bool,result:Dictionary)->Dictionary:
	var works=sim.works
	var type:String=order.type
	match type:
		"build":
			# of those selected the one with the least to do, then the nearest
			var at:Vector2=order.target.at if order.has("target") else works.build.centre(order.get("cell",Vector2i.ZERO))
			var builders=mine.duplicate()
			builders.sort_custom(func(a,b):
				var x=a.queue.size()+int(a.order.type=="build")
				var y=b.queue.size()+int(b.order.type=="build")
				return x<y or (x==y and a.pos().distance_squared_to(at)<b.pos().distance_squared_to(at)))
			var u=builders[0]
			# too little energy now, but a station stands in somebody's line: it goes behind that one
			var need:int=sim.purses[team].energy_of(str(order.get("what","")))
			var more=0
			if not order.has("target") and sim.purses[team].no_energy(need)!="":
				for b in builders:
					var add:int=works.build.promised(b)
					more=maxi(more,add)
					if sim.purses[team].no_energy(need,add)=="":
						u=b
						more=add
						queued=true
						break
			var o={"type":"build"}
			if order.has("target"):
				if queued and u.queue.size()>=int(sim.book.move.queue):
					result.reason="Очередь приказов полна"
					return result
				var t=order.target
				if not t.alive or t.team!=team or not t.building() or t.progress>=1.:
					result.reason="Достраивать нечего"
					return result
				o.merge({"target":t,"what":t.kind,"point":t.at})
			else:
				if queued and u.queue.size()>=int(sim.book.move.queue):
					result.reason="Очередь приказов полна"
					return result
				var what:String=order.get("what","")
				var cell:Vector2i=order.get("cell",Vector2i.ZERO)
				if what in works.build.TYPES and not order.get("_exact",false): cell=works.build.nearby(team,what,cell,order.get("yaw",-1.))
				var placed=works.build.place(team,what,cell,order.get("yaw",-1.),more)
				if placed.reason!="":
					result.reason=placed.reason
					return result
				o.merge({"plan":placed.plan,"what":placed.plan.type,"point":works.build.centre(placed.plan.cell)})
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("construction_builder_selected",team,"Orders.work",{"builder":u.id,"queued":queued,"command":sim.diagnostic_command(o)})
			give(u,o,queued)
			result.done=[u]
		"gather":
			var d=works.deposits.at(order.point) if order.has("point") else null
			for u in mine:
				if queued and u.queue.size()>=int(sim.book.move.queue):
					result.reason="Очередь приказов полна"
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_refused",team,"Orders.work",{"unit":u.id,"reason":result.reason})
					continue
				var o={"type":"gather","dep":d}
				if d!=null: o.point=d.at
				give(u,o,queued)
				result.done.append(u)
		"return_cargo":
			for u in mine:
				if u.job.load<=0.:
					result.reason="Кузов пустой"
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_refused",team,"Orders.work",{"unit":u.id,"reason":result.reason})
				else:
					if queued and u.queue.size()>=int(sim.book.move.queue):
						result.reason="Очередь приказов полна"
						continue
					var o={"type":"return_cargo"}
					if order.has("dock"): o.dock=order.dock      # the id of the dock clicked: harvest.gd looks again on the way
					give(u,o,queued)
					result.done.append(u)
		"rally":
			if not order.has("point"):
				result.reason="Не указана точка"
				return result
			for u in mine:
				u.job.rally=order.point
				u.job.rally_ore=works.deposits.at(order.point)!=null      # sent to dig: produce.gd
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("rally_set",u.team,"Orders.work",{"unit":u.id,"point":order.point})
				result.done.append(u)
		"produce","train","study":
			# the shortest queue takes the order
			var list=mine.filter(func(u): return u.progress>=1.)
			if list.is_empty():
				result.reason="Ещё строится"
				return result
			list.sort_custom(func(a,b): return a.job.queue.size()<b.job.queue.size())
			if FactoryLevels.on(sim.econ) and (type=="produce" or (type=="train" and not SRules.local_workers(sim.econ))):
				var need=1
				if type=="produce" and sim.econ.tier.hull.has(order.get("hull","")) and sim.econ.tier.gun.has(order.get("gun","")): need=sim.purses[team].tank_tier(order.hull,order.gun)
				var legal=list.filter(func(f): return FactoryLevels.can_make(f,need)=="")
				if legal: list=legal
			var u=list[0]
			# laboratories differ in price: among equal queues the cheapest, as the screen shows it
			if type=="study" and works.tech.book.has(order.get("what","")): u=works.tech.taker(works.tech.book[order.what],list)
			if sim.diagnostic_full.is_valid(): sim.diagnostic_event("queue_building_selected",team,"Orders.work",{"building":u.id,"kind":type,"eligible":list.map(func(v): return {"id":v.id,"queue":v.job.queue.size()})})
			var reason=works.tech.order_study(u,order.get("what","")) if type=="study" else works.produce.order_tank(u,order.get("hull",""),order.get("gun",""),order.get("hull_mod",0),order.get("gun_mod",0)) if type=="produce" else works.produce.order_worker(u,order.get("what",""))
			if reason!="": result.reason=reason
			else: result.done=[u]
		"research":
			var reason=works.produce.order_research(mine[0])
			if reason!="": result.reason=reason
			else: result.done=[mine[0]]
		"cancel":
			# unfinished walls all come down; of finished buildings one gives up one order: the first that has it
			var one=false
			for u in mine:
				if u.kind=="tank" and PaidMods.on(sim.econ):
					var why=PaidMods.cancel(sim,u)
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":why=="","reason":why})
					if why=="": result.done.append(u)
					else: result.reason=why
					continue
				if u.progress>=1. and one:
					if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_not_selected",team,"Orders.work",{"unit":u.id,"reason":"one_finished_building_per_cancel"})
					continue
				var reason=works.cancel_site(u) if u.progress<1. else works.produce.cancel(u,int(order.get("at",-1)))
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":reason=="","reason":reason})
				if reason!="":
					result.reason=reason
					continue
				one=one or u.progress>=1.
				result.done.append(u)
		"demolish":
			for u in mine:
				var reason=works.demolish(u)
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":reason=="","reason":reason})
				if reason!="": result.reason=reason
				else: result.done.append(u)
		"factory_level":
			var reason=FactoryLevels.order_level(sim,mine[0])
			if reason!="": result.reason=reason
			else: result.done=[mine[0]]
		"pace","refit":
			for u in mine:
				var reason=works.tech.order_refit(u) if type=="refit" else works.tech.set_pace(u,int(order.get("to",0)))
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":reason=="","reason":reason})
				if reason!="": result.reason=reason
				else: result.done.append(u)
		# the buildings of T3, late.gd: {"to":"elements"|"minerals"}; ward: to tanks, or to a generator with "targets"
		"trade":
			var ready=mine.filter(func(u): return u.progress>=1.)
			var b=ready[0] if ready else mine[0]
			var reason=works.late.trade.order(b,order.get("to",""))
			if reason!="": result.reason=reason
			else: result.done=[b]
		"ignite":
			for u in mine:
				var reason=works.late.drive.ignite(u)
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":reason=="","reason":reason})
				if reason!="": result.reason=reason
				else: result.done.append(u)
		"ward":
			result=works.late.ward.give(team,mine.filter(func(u): return u.combat())+order.get("targets",[]),mine.filter(func(u): return u.building()))
		"modification":
			for u in mine:
				var to:=int(order.get("to",0))
				var reason="Ещё строится" if u.progress<1. else R2.set_mode(u,to) if u.kind=="separator" else works.tech.set_mod(u,to)
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":reason=="","reason":reason})
				if reason!="": result.reason=reason
				else: result.done.append(u)
		"upgrade":
			for u in mine:
				var reason=works.upgrade(u,order.get("part",""),order.get("hull_mod"),order.get("gun_mod"))
				if sim.diagnostic_full.is_valid(): sim.diagnostic_event("unit_order_outcome",team,"Orders.work",{"unit":u.id,"order_type":type,"accepted":reason=="","reason":reason})
				if reason!="": result.reason=reason
				else: result.done.append(u)
	if result.done: issued.emit(team,result.done,order,queued)
	return result

func give(u,o:Dictionary,queued:bool):
	var unload_now=o.type=="return_cargo" and u.order.type=="gather" and u.order.get("dep")==null and u.queue.is_empty()
	if queued and not u.idle() and not unload_now:
		u.queue.append(o)
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_queued",u.team,"Orders.give",{"unit":u.id,"command":sim.diagnostic_command(o),"index":u.queue.size()-1})
	else:
		if sim.diagnostic_full.is_valid(): sim.diagnostic_event("command_queue_cleared",u.team,"Orders.give",{"unit":u.id,"commands":u.queue.map(func(q): return sim.diagnostic_command(q)),"reason":"replaced_or_unload_now"})
		u.queue.clear()
		sim.drill.start(u,o)
