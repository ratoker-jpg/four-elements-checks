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
	var a=sim.spawn_tank(0,["wasp","smoky",0,0],sim.field.settle(hq().at+Vector2(12.,12.),2.),Vector2.RIGHT)
	var target=sim.spawn_worker(1,"harvester",sim.field.settle(hq(1).at+Vector2(-12.,-12.),2.),Vector2.LEFT)
	var known:Vector2=target.pos()
	ok("visible attack accepted",issue([a],{"type":"attack","target":target}).done==[a])
	sim.sight=func(_team,u): return u!=target
	target.m.p=known+Vector2(0.,20.)
	sim.drill.think(a.c)
	ok("hidden target grace uses only known point",a.order.type=="attack" and a.m.goal==known)
	var settled:Vector2=sim.field.settle(known,a.m.keep)
	sim.drill.tick(a,.6)
	ok("native lost grace still becomes attack move",a.order.type=="attack_move" and a.order.point==settled)
	sim.sight=Callable()
