extends "res://rts/tests/kit.gd"
# Where a harvester goes by itself when its deposit is dug out (brief 64): auto/run.ps1 check_gather
const Senses=preload("res://rts/senses.gd")

func _initialize(): go.call_deferred()
func pick(u):
	var got=works.deposits.choose(u)
	return got[0] if got else null
func go():
	await stage()
	open("duel")
	Senses.headless(sim)
	run(3.)
	var dep=works.deposits
	var known=dep.list.filter(func(d): return dep.scouted(0,d))
	ok("the ore at home is scouted from the first seconds",known.size()>=4,"%d of %d"%[known.size(),dep.list.size()])
	var u=of("harvester")[0]
	ok("both harvesters found work",of("harvester").all(func(h): return h.job.dep!=null),"")
	ok("the choice is a scouted one",pick(u)!=null and dep.scouted(0,pick(u)),"")
	# the enemy's gun at the best place
	var first=pick(u)
	var guest=sim.spawn_tank(1,["wasp","smoky",0,0],sim.field.settle(first.at+Vector2(9,9),2.),Vector2.UP)
	run(.6)
	ok("a deposit beside an enemy tank is passed over",sim.visible_to(0,guest) and pick(u)!=first,"")
	sim.hurt(guest,1e9)
	run(.6)
	dep.fear(0,first)
	var other=pick(u)
	ok("the place a harvester has fled from is avoided for a while",other!=first,"")
	dep.feared.clear()
	# everything scouted is dug out
	var said=[]
	sim.note.connect(func(team,text): if team==0: said.append(text))
	for h in of("harvester"): h.job.load=0.
	for i in 3:
		for d in dep.list: if not d.dead and dep.scouted(0,d): dep.take(d,1e9)
		run(4.)
	run(30.)
	ok("nothing scouted is left: the harvesters stand and ask",of("harvester").all(func(h): return h.order.type=="idle") and said.size()==1 and "нечего копать" in said[0],str(said))
	var far=dep.list.filter(func(d): return not d.dead and not d.endless and dep.way(0,d)<10000.)
	far.sort_custom(func(a,b): return dep.way(0,a)<dep.way(0,b))
	sim.vision.reveal(0,far[0].at,2.,12.)
	run(6.)
	ok("a newly scouted deposit is taken without an order",of("harvester").any(func(h): return h.job.dep==far[0]),"")
	# the other side is the computer's
	var h1=of("harvester",1)[0]
	for d in dep.list: if dep.scouted(1,d): dep.fear(1,d)
	var shy=dep.choose(h1).is_empty()
	dep.bold[1]=true
	ok("the computer's side goes on rather than stands",shy and not dep.choose(h1).is_empty(),"")
	dep.careful=false
	dep.bold.clear()
	ok("switched off, the choice is the old one",dep.choose(u).size()==2,"")
	await close()
	# a series may give the bases another store of ore without touching the maps
	const D=preload("res://rts/deposits.gd")
	var store=func(team:int): return works.deposits.list.filter(func(d): return not d.endless and d.at.distance_to(hq(team).at)<D.HOME_ORE).reduce(func(a,d): return a+d.left,0.)
	var rest=func(): return works.deposits.list.filter(func(d): return not d.endless and range(2).all(func(t): return d.at.distance_to(hq(t).at)>=D.HOME_ORE)).reduce(func(a,d): return a+d.left,0.)
	open("duel")
	var was=[store.call(0),store.call(1),rest.call()]
	var told:=float(sim.econ.get("home_stock",0.))      # rules.json: what every base holds in an ordinary match
	await close()
	D.trial=3000.
	open("duel")
	var now=[store.call(0),store.call(1),rest.call()]
	await close()
	D.trial=0.
	open("duel")
	var again=[store.call(0),store.call(1),rest.call()]
	await close()
	ok("the store at every base is as told, the field as it was, and the map is itself again afterwards",absf(now[0]-3000.)<1. and absf(now[1]-3000.)<1. and is_equal_approx(now[2],was[2]) and again==was and absf(was[0]-told)<1.,"%s, %s, %s"%[str(was),str(now),str(again)])
	# rules.json may tell a match of two one store and a match of four another
	open("duel")
	works.deposits.cfg.home_stock={"2":5000.,"4":6000.}
	works.deposits.stock_home()
	var two=store.call(0)
	sim.lost.append_array([false,false])
	works.deposits.stock_home()
	var four=store.call(0)
	works.deposits.cfg.home_stock={"2":5000.}
	works.deposits.stock_home()
	var same=store.call(0)
	works.deposits.cfg.erase("home_stock")
	sim.lost.resize(2)
	await close()
	ok("two and four players get their own store, no number leaves it alone",absf(two-5000.)<1. and absf(four-6000.)<1. and same==four,"%.0f, %.0f, %.0f"%[two,four,same])
	print("END PASS ",passed," BAD ",failed)
	quit()
