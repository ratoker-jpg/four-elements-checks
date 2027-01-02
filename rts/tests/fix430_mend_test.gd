extends "res://rts/tests/kit.gd"
# Brief 430, part 4: an Isida mends the own harvesters and builders (rules.json, "mend_workers"; on in Profile C).
# Real match, real machines, no bots.
#   godot --headless --path . --script rts/tests/fix430_mend_test.gd
const RulesMode=preload("res://rts/rules_mode.gd")

func _initialize(): go.call_deferred()

func go():
	for rules in ["","c"]:
		RulesMode.use(rules)
		await stage()
		if rules=="": await old()
		else: await order_of_care()
		world.queue_free()
		await process_frame
	RulesMode.use("c")
	await stage()
	await on_a_trip()
	world.queue_free()
	await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))

func place(x:float,z:float=0.)->Vector2:
	var f:Vector2=hq().get_meta("front")
	return hq().at+f*(30.+z)+Vector2(-f.y,f.x)*x
func tank(team:int,gun:String,p:Vector2):
	return sim.spawn_tank(team,["wasp",gun,0,0],p,Vector2.RIGHT)
func worker(team:int,kind:String,p:Vector2,share:=.5):
	var w=sim.spawn_worker(team,kind,p,Vector2.RIGHT)
	if kind=="harvester": w.job.auto=false
	w.hp_left=w.full*share
	return w
func share(u)->float: return u.hp_left/u.full

func old():
	open("bare")
	var medic=tank(0,"isida",place(0.))
	var w=worker(0,"harvester",place(6.))
	run(5.)
	ok("old: the switch is off, a worker is left as it is",not sim.fight.mending and near_(share(w),.5) and sim.fight.tends.is_empty(),"%.2f"%share(w))
	await close()

func near_(a:float,b:float)->bool: return absf(a-b)<.001

func order_of_care():
	open("bare")
	var medic=tank(0,"isida",place(0.))
	ok("new: the switch is on",sim.fight.mending)
	for kind in ["harvester","builder"]:
		var w=worker(0,kind,place(6.))
		var had:float=share(w)
		run(4.)
		ok("new: the "+kind+" is mended by the beam",share(w)>had+.05,"%.2f -> %.2f"%[had,share(w)])
		run(60.,func(): return share(w)>.999)
		ok("new: the "+kind+" is mended to the end and let go",share(w)>.999,"%.2f"%share(w))
		run(1.)
		ok("new: nothing left to do",sim.fight.tends.is_empty())
		sim.hurt(w,1e9)
		run(1.)
	# 1: a badly hurt tank before the worker
	var mate=tank(0,"smoky",place(-7.))
	var w=worker(0,"harvester",place(7.))
	mate.body.hp=mate.body.max_hp*.4
	run(2.)
	ok("a badly hurt tank comes before the worker",medic.c.friend==mate.body and near_(share(w),.5),"mate %.2f worker %.2f"%[mate.body.hp/mate.body.max_hp,share(w)])
	# 2: the worker before a scratched tank
	mate.body.hp=mate.body.max_hp*.8
	run(1.5)                                   # till its next look the beam is still on the tank
	var left:float=mate.body.hp
	var then:=share(w)
	run(2.)
	ok("the worker comes before a scratched tank",sim.fight.tends.get(medic.c)==w and share(w)>then and near_(mate.body.hp,left),"mate %.2f worker %.2f -> %.2f"%[mate.body.hp/mate.body.max_hp,then,share(w)])
	# 3: then the scratched tank
	run(60.,func(): return share(w)>.999)
	run(3.)
	ok("then the scratched tank",mate.body.hp>mate.body.max_hp*.8,"%.2f"%(mate.body.hp/mate.body.max_hp))
	var theirs=worker(1,"harvester",place(5.,3.))
	var had:float=share(theirs)
	sim.fight.tends.erase(medic.c)
	run(1.)
	ok("a rival's worker is not mended",sim.fight.tends.get(medic.c)!=theirs and share(theirs)<=had+.0001,"%.2f"%share(theirs))
	await close()

# A harvester on its way keeps its trip while it is being mended.
func on_a_trip():
	open("bare")
	var w=worker(0,"harvester",place(0.,-6.),.4)
	var medic=tank(0,"isida",place(4.,-6.))
	issue([w],{"type":"gather","dep":null})
	var start:Vector2=w.pos()
	run(8.)
	ok("a harvester on its trip is mended and does not stop",share(w)>.45 and w.order.type=="gather" and w.pos().distance_to(start)>3.,"%.2f, %.1f m, %s"%[share(w),w.pos().distance_to(start),w.job.state])
	run(40.)
	ok("the Isida did not go after it across the map",medic.pos().distance_to(medic.anchor)<30.+medic.body.weapon_range,"%.1f m"%medic.pos().distance_to(medic.anchor))
	await close()
