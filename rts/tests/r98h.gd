extends "res://rts/tests/kit.gd"
# Review 98, hardbot: can one fast tank lure the guards away? (check_r98h bait.<level>)
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	var level=OS.get_cmdline_user_args()[0].get_slice(".",1)
	var far=[]
	var left=[]
	for seed_ in [1,2,3,4]:
		open("duel")
		sim.rng.seed+=seed_*1009
		sim.fight.rng.seed+=seed_
		Senses.headless(sim)
		var bot=Bot.join(sim,0,level,seed_,"economy")
		bot.cfg=bot.cfg.duplicate()
		bot.cfg.first=1e9
		sim.objects.on=false
		var g:Vector2=bot.war.gather_point()
		for i in 8: sim.spawn_tank(0,["hunter","smoky",1,1],sim.field.settle(g+Vector2(i%4*5.-8.,i/4*5.-2.),2.5),Vector2.DOWN)
		var till=sim.clock+15.
		while sim.clock<till: sim.step(.04)
		var guards=of("tank").filter(func(u): return u.body.hull_type=="hunter")
		var out:Vector2=sim.field.settle(g.move_toward(Vector2.ZERO,20.),2.5)
		var bait=sim.spawn_tank(1,["wasp","smoky",0,0],out,g.direction_to(Vector2.ZERO))
		bait.body.max_hp=1e6
		bait.body.hp=1e6
		sim.drill.start(bait,{"type":"hold"})
		var most=0.
		var gone={}
		var from=sim.clock
		var ran=false
		while sim.clock-from<30.:
			sim.step(.04)
			if not ran and sim.clock-from>4.:
				ran=true
				sim.orders.issue(1,[bait],{"type":"move","point":sim.field.settle(Vector2.ZERO,2.5)})
			for u in guards:
				var d=u.pos().distance_to(g)
				most=maxf(most,d)
				if d>45.: gone[u.id]=true
		far.append(int(most))
		left.append(gone.size())
		await close()
	print("  ",level,": farthest guard from the gathering point, m ",far,", guards lured over 45 m, of 8: ",left)
	ok("%s is not lured"%level,left.max()<=2,str(left))
	print("END PASS ",passed," BAD ",failed)
	quit()
