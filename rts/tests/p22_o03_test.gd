extends "res://rts/tests/kit.gd"
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	RulesMode.use("s")
	await stage()
	open("bare")
	check_case()
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
func check_case():
	var p:Vector2=hq().at+Vector2(12.,12.)
	var fast=sim.spawn_tank(0,["wasp","smoky",0,0],sim.field.settle(p,2.),Vector2.RIGHT)
	var slow=sim.spawn_tank(0,["mammoth","smoky",0,0],sim.field.settle(p+Vector2(0.,7.),2.),Vector2.RIGHT)
	ok("group issued",issue([fast,slow],{"type":"move","point":p+Vector2(35.,0.)}).done.size()==2)
	ok("same order group identity",is_same(fast.order.group,slow.order.group))
	# Control the distance guard: both are exactly ten metres from their own issued points.
	fast.m.p=fast.order.point-Vector2(10.,0.)
	slow.m.p=slow.order.point-Vector2(10.,0.)
	ok("same group retains slowest cap",sim.drill.shared(fast,fast.order)<1.)
	ok("retask accepted",issue([slow],{"type":"move","point":p+Vector2(35.,30.)}).done==[slow])
	ok("retask has different group identity",not is_same(fast.order.group,slow.order.group))
	slow.m.p=slow.order.point-Vector2(10.,0.)
	ok("retasked same-type unit no longer limits old group",is_equal_approx(sim.drill.shared(fast,fast.order),1.))
