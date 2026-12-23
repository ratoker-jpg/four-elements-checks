extends "res://rts/tests/modes_test.gd"
# Review 98, two against two: check_r98t aim | duo.<map>.<seed>
func go():
	var a=OS.get_cmdline_user_args()[0].split(".")
	await call("part_"+a[0],a)
	print("END PASS ",passed," BAD ",failed)
	quit()

# Side 0 is out, its tank waits for the blast in front of an enemy; its living ally shoots at the same enemy from farther off.
func part_aim(_a):
	await put_map("four")
	for out_ in [false,true]:
		begin(lobby("four","2x2").sides(),"duel",1,true)
		for n in 4: for u in sim.units_of(n): if u.combat(): sim.fight.damage(u.body,1e9,null)
		go_on(.3)
		var hq0=sim.bases[0]
		var f:Vector2=hq0.get_meta("front")
		var at:Vector2=hq0.at+f*30.
		var foe=sim.spawn_tank(2,["hunter","smoky",1,1],sim.field.settle(at,2.),-f)
		var near=sim.spawn_tank(0,["hunter","smoky",1,1],sim.field.settle(at+Vector2(-f.y,f.x)*9.,2.),f)
		var mate=sim.spawn_tank(1,["hunter","smoky",1,1],sim.field.settle(at-Vector2(-f.y,f.x)*17.,2.),f)
		for u in [foe,near,mate]:
			u.body.max_hp=1e5
			u.body.hp=1e5
			sim.drill.start(u,{"type":"hold"})
		# many things to blow up, so the tank waits for its turn
		go_on(3.)
		if out_: fell(0)
		var wrong=0
		var all=0
		var hit=mate.body.hp
		var from=sim.clock
		while sim.clock-from<2.5 and near.alive:
			sim.step(STEP)
			all+=1
			if foe.c.foe==near.body: wrong+=1
		print("  side 0 ","out" if out_ else "in the game",": the enemy aims at its tank ",wrong," of ",all," steps in ",snappedf(sim.clock-from,.1)," s, its ally has lost ",int(hit-mate.body.hp),", the enemy ",int(1e5-foe.body.hp))
		if out_: ok("the enemy does not spend his shells on what is out",wrong<all*.3,"%d of %d"%[wrong,all])
		s.finish()
		await process_frame
		await process_frame

func part_duo(a):
	await put_map(a[1])
	var sides=lobby(a[1],"2x2").sides()
	begin(sides,"duel",int(a[2]),true)
	var bots=[]
	for n in sides.size(): bots.append(Bot.join(sim,n,"medium",int(a[2])*7+n))
	var gone=[]              # [side, second, orders of its bot then, of the ally's, units 5 s later]
	var bad={}
	var till=float(a[3]) if a.size()>3 else 1800.
	while sim.clock<till and sim.winner<0:
		sim.step(STEP)
		for n in 4:
			if sim.out(n) and not gone.any(func(q): return q[0]==n):
				gone.append([n,snappedf(sim.clock,.1),bots[n].count,range(4).filter(func(k): return k!=n and not sim.hostile(k,n)).map(func(k): return bots[k].count)[0],-1])
		for q in gone:
			if q[4]<0 and sim.clock-q[1]>5.:
				q[4]=sim.units_of(q[0]).size()
				if q[4]>0: bad["left"]=true
			if bots[q[0]].count!=q[2]: bad["orders of a side that is out"]=true
			if sim.objects.pads.any(func(p): return p.owner==q[0] or p.holder==q[0]): bad["an object of a side that is out"]=true
			if sim.objects.effects.any(func(e): return e.by==q[0] or e.team==q[0]): bad["a buff of a side that is out"]=true
			if sim.purses[q[0]].used()>0 and sim.clock-q[1]>5.: bad["energy taken by a side that is out"]=true
			if sim.fight.crews.any(func(c): return c.team==q[0]) and sim.clock-q[1]>5.: bad["crews of a side that is out"]=true
	print("  ",a[1]," seed ",a[2],", ",int(sim.clock)," s, winner ",sim.winner,", out [side, second, orders, orders of its ally then, left after 5 s] ",gone,", orders at the end ",bots.map(func(b): return b.count),", surrendered ",sim.lost)
	ok("%s.%s: nothing of a side that is out goes on"%[a[1],a[2]],bad.is_empty(),str(bad))
	ok("%s.%s: the ally plays on"%[a[1],a[2]],gone.all(func(q): return sim.winner>=0 and sim.clock-q[1]<5. or range(4).any(func(k): return k!=q[0] and not sim.hostile(k,q[0]) and (bots[k].count>q[3] or sim.out(k)))))
