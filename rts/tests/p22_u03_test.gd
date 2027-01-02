extends "res://rts/tests/kit.gd"
# Isolated virtual game command-card check. No full match, no simulation clock advancement.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func card(id:String)->Dictionary:
	for x in s.ui.commands():
		if x.id==id: return x
	return {}
func house(kind:String,ready:=true):
	var c=cell(kind)
	ok("legal staging cell: "+kind,c.x!=-999)
	if c.x==-999: return null
	return put(0,kind,c) if ready else works.raise_building(0,kind,works.build.centre(c),maxf(0.,works.build.auto_yaw(0,kind,c)),purse().price(kind))
func go():
	RulesMode.use("s")
	await stage()
	open("bare")
	rich(0,20000.,1000.)
	await check_card()
	await close()
	world.queue_free()
	await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))

func check_card():
	var a=sim.spawn_worker(0,"harvester",hq().at+Vector2(12.,0.),Vector2.RIGHT)
	var b=sim.spawn_worker(0,"harvester",hq().at+Vector2(16.,0.),Vector2.RIGHT)
	a.job.load=0.
	b.job.load=40.
	s.selection.set_units([a,b])
	var c=card("return_cargo")
	ok("first empty, second loaded: group command available",not c.is_empty() and c.enabled,str(c))
	var r=issue([a,b],{"type":"return_cargo"})
	ok("native group sends loaded actor only",r.done==[b] and b.order.type=="return_cargo")
	a.job.load=0.
	b.job.load=0.
	c=card("return_cargo")
	ok("both empty: command remains unavailable",not c.is_empty() and not c.enabled and c.reason=="Кузов пустой",str(c))
