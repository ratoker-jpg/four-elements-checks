extends "res://rts/tests/kit.gd"
# Independent look at econ247: what the checks of the author do not cover.
const ALL=["gate_order","gate_order_cost","dead_factory","refit_line","two_factories","dead_first","same_side","fresh_two","chain_dead","loaded","return_line","hold_line","empty_line","flee_line","recall","auto_shift"]

func _initialize(): go.call_deferred()
func go():
	await stage()
	for part in ALL:
		open("bare")
		rich()
		print("-- ",part)
		call("test_"+part)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)

func worker(kind:String):
	var front:Vector2=hq().get_meta("front")
	return sim.spawn_worker(0,kind,hq().at+front*14.,front)
func yard()->Array:
	var plant=put(0,"powerplant",cell("powerplant"))
	return [plant,put(0,"factory",cell("factory"))]
func far()->Vector2: return sim.field.settle(hq().at+hq().get_meta("front")*24.,2.)

# No builder alive or ordered, a tank is half out of the gate, a builder is ordered.
func test_gate_order():
	var f=yard()[1]
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	var t0=run(60.,func(): return f.job.phase=="exit")
	run(1.)
	var m=f.job.mover
	var out=m.p.distance_to(f.at) if m else -1.
	var phase=f.job.phase
	var used=purse().used()
	var money=purse().minerals
	issue([f],{"type":"train","what":"builder"})
	var stays=f.job.mover!=null
	var t=run(60.,func(): return works.stats[0].tanks==1)
	print("FACT gate_order: phase %s, tank %.1f m from the middle (wall at %.1f), made in %.1f s; after the order still there %s; out after %.1f s more; paid %.0f, energy +%d"%[phase,out,f.half,t0+1.,stays,t,money-purse().minerals,purse().used()-used])
	ok("gate_order: a tank driving out is not taken from the gate",stays)

func test_gate_order_cost():
	var f=yard()[1]
	var money=purse().minerals
	issue([f],{"type":"produce","hull":"wasp","gun":"smoky"})
	run(60.,func(): return f.job.phase=="exit")
	issue([f],{"type":"train","what":"builder"})
	while not f.job.queue.is_empty(): if works.produce.cancel(f)!="": break
	print("FACT gate_order_cost: lost %.2f after cancelling both"%(money-purse().minerals))
	ok("gate_order_cost: no money is made or taken twice",purse().minerals<=money+.01)

# The builder was moved forward, then the factory falls: the grid is free again.
func test_dead_factory():
	var b=worker("builder")
	var f=yard()[1]
	issue([f],{"type":"train","what":"harvester"})
	issue([f],{"type":"train","what":"builder"})
	run(2.)
	sim.hurt(b,b.hp_left)
	run(1.)
	var first=f.job.queue[0].kind
	var plants=purse().used()
	sim.hurt(f,f.hp_left)
	print("FACT dead_factory: first %s, used %d -> %d"%[first,plants,purse().used()])
	ok("dead_factory: both reserves and the factory are freed",first=="builder" and plants-purse().used()==10)

func test_refit_line():
	var b=worker("builder")
	purse().tier=2
	works.tech.free=false
	var f=yard()[1]
	works.tech.learn(0,"factory_temper")
	issue([f],{"type":"train","what":"harvester"})
	issue([f],{"type":"train","what":"builder"})
	run(1.)
	var r=issue([f],{"type":"refit"})
	run(1.)
	sim.hurt(b,b.hp_left)
	var t=run(80.,func(): return not of("builder").is_empty() or not of("harvester").is_empty())
	ok("refit_line: after the refit the builder is first",r.done==[f] and of("builder").size()==1 and of("harvester").is_empty(),"%.1f s %s"%[t,r.reason])

# Two factories, a builder paid in each: one of them hurries, nothing is lost.
func test_two_factories():
	var b=worker("builder")
	var y=yard()
	var f=y[1]
	var g=put(0,"factory",cell("factory"))
	put(0,"powerplant",cell("powerplant"))
	for x in [f,g]:
		issue([x],{"type":"train","what":"harvester"})
		issue([x],{"type":"train","what":"builder"})
	run(2.)
	sim.hurt(b,b.hp_left)
	run(.1)
	var firsts=[f.job.queue[0].kind,g.job.queue[0].kind]
	run(40.)
	ok("two_factories: one jumps, all four come out",firsts.count("builder")==1 and of("builder").size()==2 and of("harvester").size()==2,"%s b%d h%d"%[firsts,of("builder").size(),of("harvester").size()])

func site_and(sides:Array)->Array:
	var at=cell("factory")
	var c=works.build.centre(at)
	var site=works.raise_building(0,"factory",c,maxf(0.,works.build.auto_yaw(0,"factory",at)),purse().price("factory"))
	var out=[site]
	for o in sides:
		var b=sim.spawn_worker(0,"builder",sim.field.settle(c+o,2.),Vector2.DOWN)
		issue([b],{"type":"build","target":site})
		out.append(b)
	return out

# The first one is killed while turning / while backing / while printing.
func test_dead_first():
	for when in ["turn","back","build"]:
		var got=site_and([Vector2(-14,0),Vector2(14,0)])
		var crew=[got[1],got[2]]
		run(60.,func(): return crew.any(func(u): return u.job.state==when))
		var first=crew.filter(func(u): return u.job.state==when)[0]
		sim.hurt(first,first.hp_left)
		var t=run(80.,func(): return got[0].progress>=1.)
		ok("dead_first "+when+": the other one finishes",got[0].progress>=1.,"%.1f s, %.2f"%[t,got[0].progress])
		for u in of("builder"): sim.hurt(u,u.hp_left)

# Both come from one side to the same berth, close behind each other.
func test_same_side():
	for gap in [Vector2(18,5),Vector2(18,3.5)]:
		var got=site_and([Vector2(14,0),gap])
		var most=0
		var seen=[0]
		var t=run(120.,func(): return got[0].progress>=1.,func(_dt): seen[0]=maxi(seen[0],[got[1],got[2]].filter(func(u): return u.job.state=="build").size()))
		run(15.)
		ok("same_side: done by one, both free",got[0].progress>=1. and seen[0]==1 and got[1].order.type=="idle" and got[2].order.type=="idle","%.1f s, at once %d, %s %s"%[t,seen[0],got[1].order.type,got[2].order.type])
		for u in of("builder"): sim.hurt(u,u.hp_left)

# A plan of one, the second sent to the walls as soon as they stand.
func test_fresh_two():
	var a=worker("builder")
	var b=worker("builder")
	issue([a],{"type":"build","what":"factory","cell":cell("factory")})
	run(60.,func(): return a.order.has("target"))
	issue([b],{"type":"build","target":a.order.target})
	var site=a.order.target
	var seen=[0]
	var t=run(90.,func(): return site.progress>=1.,func(_dt): seen[0]=maxi(seen[0],[a,b].filter(func(u): return u.job.state=="build").size()))
	run(15.)
	ok("fresh_two: one prints, both free after",site.progress>=1. and seen[0]==1 and a.order.type=="idle" and b.order.type=="idle","%.1f s"%t)

func two(h)->Array:
	var out=works.deposits.ranked(0).filter(func(p): return not p[1].endless and not p[1].dead and p[0]<10000.).map(func(p): return p[1])
	return out

# A, then B, then a drive; B is gone before A.
func test_chain_dead():
	var h=worker("harvester")
	var d=two(h)
	issue([h],{"type":"gather","point":d[0].at})
	issue([h],{"type":"gather","point":d[1].at},true)
	issue([h],{"type":"move","point":far()},true)
	run(1.)
	works.deposits.take(d[1],d[1].left)
	run(1.)
	works.deposits.take(d[0],d[0].left)
	run(1.)
	ok("chain_dead: past the dead one to the drive",h.order.type=="move" and h.queue.is_empty(),"%s %d"%[h.order.type,h.queue.size()])

# Full, on the way home when the deposit is gone: delivers, then the next order.
func test_loaded():
	var h=worker("harvester")
	var d=two(h)
	issue([h],{"type":"gather","point":d[0].at})
	issue([h],{"type":"move","point":far()},true)
	run(120.,func(): return h.job.state=="home")
	var load=h.job.load
	works.deposits.take(d[0],d[0].left)
	run(1.)
	var kept=h.order.type
	run(60.,func(): return h.order.type=="move")
	ok("loaded: delivers first",kept=="gather" and h.order.type=="move" and purse().handed>=load-.1,"%.0f of %.0f"%[purse().handed,load])

func test_return_line():
	var h=worker("harvester")
	var d=two(h)
	issue([h],{"type":"gather","point":d[0].at})
	run(120.,func(): return h.job.load>20.)
	var r=issue([h],{"type":"return_cargo"},true)
	issue([h],{"type":"move","point":far()},true)
	works.deposits.take(d[0],d[0].left)
	run(90.,func(): return h.order.type=="move")
	ok("return_line: cargo, then the drive",r.done==[h] and h.order.type=="move" and purse().handed>20.,"%.0f"%purse().handed)

func test_hold_line():
	var h=worker("harvester")
	var d=two(h)
	issue([h],{"type":"gather","point":d[0].at})
	issue([h],{"type":"hold"},true)
	run(1.)
	works.deposits.take(d[0],d[0].left)
	run(3.)
	ok("hold_line: stands",h.order.type=="hold" and h.queue.is_empty() and not h.job.auto,h.order.type)

# G with nothing to dig at that moment and a drive behind it in the same instant.
func test_empty_line():
	var h=worker("harvester")
	for d in works.deposits.list: d.dead=true
	issue([h],{"type":"gather"})
	issue([h],{"type":"move","point":far()},true)
	run(20.)
	print("FACT empty_line: ",h.order.type,", still queued ",h.queue.size())
	ok("empty_line: the drive is not stuck for ever",h.queue.is_empty())
	for d in works.deposits.list: d.dead=false

func test_flee_line():
	var h=worker("harvester")
	var d=two(h)
	issue([h],{"type":"gather","point":d[0].at})
	issue([h],{"type":"move","point":far()},true)
	h.job.brave=0.
	run(2.)
	h.job.brave=0.
	sim.hurt(h,5.)
	run(1.)
	var state=h.job.state
	works.deposits.take(d[0],d[0].left)
	run(20.,func(): return h.order.type=="move")
	ok("flee_line: after the fright the next order",state=="flee" and h.order.type=="move",state+" "+h.order.type)

# Called back by a plain order: the line is gone.
func test_recall():
	var h=worker("harvester")
	var d=two(h)
	issue([h],{"type":"gather","point":d[0].at})
	issue([h],{"type":"gather","point":d[1].at},true)
	run(2.)
	issue([h],{"type":"move","point":far()})
	works.deposits.take(d[0],d[0].left)
	run(30.)
	ok("recall: no old order comes back",h.order.type=="idle" and h.queue.is_empty() and d[1].users.is_empty(),h.order.type)

# Digs by itself; Shift and a drive in the middle: how long until it goes.
func test_auto_shift():
	var h=worker("harvester")
	h.job.auto=true
	run(3.)
	issue([h],{"type":"move","point":far()},true)
	var t=run(150.,func(): return h.order.type=="move")
	ok("auto_shift: goes after the trip",h.order.type=="move","%.1f s"%t)

