extends "res://rts/tests/kit.gd"
# Review 98, playtest: a building ordered on the energy of a station that somebody else has eaten, with a second station behind it
func _initialize(): go.call_deferred()
func go():
	await stage()
	open("bare")
	rich(0,3000.)
	var p=purse(0)
	var b=sim.spawn_worker(0,"builder",hq(0).at+hq(0).get_meta("front")*14.,Vector2.DOWN)
	run(.5)
	p.reserve("fill",p.spare()-2)
	var said=[]
	sim.note.connect(func(t,text): if t==0: said.append([int(sim.clock),text]))
	var used=[]
	var put_=func(type):
		var c=cell(type,0,null,used)
		used.append(c)
		var r=sim.orders.issue(0,[b],{"type":"build","what":type,"cell":c,"yaw":-1.},true)
		print("  ordered ",type,": ",r.reason if r.done.is_empty() else "yes",", in line ",b.queue.size()+int(b.order.type=="build"))
	put_.call("powerplant")
	put_.call("factory")
	put_.call("powerplant")
	run(120.,func(): return of("powerplant").any(func(u): return u.progress>=1.))
	p.reserve("tanks",p.spare()-2)          # the army has ordered on that energy meanwhile
	var from=sim.clock
	run(120.)
	print("  station ready at ",int(from)," s; two minutes later: order ",b.order.get("what","-")," ",b.order.type,", state ",b.job.state,", behind it ",b.queue.size(),", spare energy ",p.spare(),", said ",said)
	ok("the builder does not stand for ever before a building whose energy is behind it in his own line",of("powerplant").size()>=2 or of("factory").size()>=1,"stations %d, factories %d"%[of("powerplant").size(),of("factory").size()])
	print("END PASS ",passed," BAD ",failed)
	quit()
