extends "res://rts/tests/kit.gd"
# A builder that drives to the site and does not move must not hang there for ever. No match.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	RulesMode.use("s")
	await stage()
	open("duel")
	rich()
	var b=works.build
	var u=of("builder")[0]
	var c=cell("powerplant")
	var money:float=purse().minerals
	var q=issue([u],{"type":"build","what":"powerplant","cell":c,"_exact":true})
	ok("the order is taken",not q.done.is_empty(),q.reason)
	if q.done.is_empty():
		print("END PASS ",passed," BAD ",failed)
		quit(1)
		return
	var plan=u.order.plan
	var notes=[]
	sim.note.connect(func(team:int,text:String):
		if team==0: notes.append(text))
	u.queue.append({"type":"hold"})
	u.job.state="to site"
	u.job.face=Vector2.RIGHT
	u.job.spot=u.m.p+Vector2(30,0)
	u.job.t=50.
	u.job.still=0.
	u.m.arrived=false
	# it moved a metre since the last look: the clock starts over
	u.job.was=u.m.p-Vector2(1,0)
	u.job.hung=39.9
	b.build_actual(u,.2)
	ok("a builder that moves keeps its order",u.order.type=="build")
	u.job.hung=39.9
	b.build_actual(u,.2)
	ok("a hung builder says so and takes the next order",u.order.type=="hold" and notes.any(func(text): return text.contains("не подъехать")),u.order.type)
	b.sweep()
	ok("the money of the plan comes back",not plan in b.plans and is_equal_approx(purse().minerals,money))
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(0 if failed==0 else 1)
