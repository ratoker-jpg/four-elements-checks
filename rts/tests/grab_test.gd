extends "res://rts/tests/kit.gd"
# The detachment for the objects with buffs and the fog over them (review 98): auto/run.ps1 check_grab [defence|scout|ring, comma separated]
#   defence  the enemy is in the base: nobody leaves for a buff, and who is on the way there comes back and stays
#   scout    a machine of the detachment is not taken for a scout
#   ring     the colour of an object does not tell who is taking it out of sight
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const STEP=.04
func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	var parts=["defence","scout","ring"]
	if args.size()>0 and args[0]!="": parts=Array(args[0].split(","))
	await stage()
	for name in parts:
		if not has_method("check_"+name):
			print("BAD no such part: ",name)
			quit(1)
			return
		await call("check_"+name)
	print("END PASS ",passed," BAD ",failed)
	quit()

func go_on(seconds:float,done:=Callable(),each:=Callable()):
	var till=sim.clock+seconds
	while sim.clock<till and sim.winner<0:
		sim.step(STEP)
		if each.is_valid(): each.call()
		if done.is_valid() and done.call(): return

func army(n:int):
	open("duel")
	Senses.headless(sim)
	var bot=Bot.join(sim,0,"medium",11,"economy")
	var g:Vector2=bot.war.gather_point()
	for i in n: sim.spawn_tank(0,["hunter","smoky",0,0],sim.field.settle(g+Vector2(i%3*5.-5.,i/3*5.-5.),2.5),Vector2.DOWN)
	return bot

func check_defence():
	var bot=army(7)
	var grab=bot.war.grab
	go_on(90.,func(): return grab.pad>=0)
	ok("in peace a detachment leaves for an object",grab.pad>=0 and grab.squad.size()==3,"%d machines at %.0f s"%[grab.squad.size(),sim.clock])
	if grab.pad<0:
		await close()
		return
	go_on(2.)
	var sent=[0]
	var pads:Array=sim.objects.pads.map(func(p): return p.at)
	# a guest that neither dies nor drives away
	var guest=sim.spawn_tank(1,["mammoth","smoky",0,0],hq(0).at+hq(0).get_meta("front")*26.,Vector2.UP)
	guest.body.max_hp=1e6
	guest.body.hp=1e6
	sim.drill.start(guest,{"type":"hold"})
	go_on(5.)
	ok("the alarm is up",not bot.war.threats().is_empty())
	ok("the detachment is called off",grab.pad<0 and grab.squad.is_empty())
	sim.orders.issued.connect(func(team,_units,o,_q): if team==0 and o.has("point") and pads.any(func(p): return p.distance_to(o.point)<8.): sent[0]+=1)
	go_on(45.)
	ok("with the enemy in the base nobody is sent to an object",sent[0]==0,"%d orders in 45 s"%sent[0])
	await close()

func check_scout():
	var bot=army(5)
	var war=bot.war
	for u in of("tank"): war.grab.squad[u.id]=true
	war.grab.pad=0
	go_on(.1)
	sim.clock=70.
	ok("all fast machines are in the detachment: no scout is taken",not war.scouting() and war.scout<0,"scout %d"%war.scout)
	await close()

func check_ring():
	open("bare")
	Senses.headless(sim)
	var o=sim.objects
	o.on=true
	go_on(1.)
	var at:Vector2=o.pads[1].at
	o.paint()
	var free:Color=o.marks[1][1]
	sim.spawn_tank(1,["mammoth","smoky",0,0],at,Vector2.RIGHT)
	go_on(6.)
	o.paint()
	ok("the enemy is taking an object out of sight",o.pads[1].holder==1 and not o.sees(sim.player,at))
	ok("its ring keeps the colour it had",o.marks[1][1].is_equal_approx(free),str(o.marks[1][1]))
	sim.vision.reveal(sim.player,at,3.,8.)
	go_on(1.)
	o.paint()
	ok("seen, it takes his colour",o.sees(sim.player,at) and not o.marks[1][1].is_equal_approx(free),str(o.marks[1][1]))
	await close()
