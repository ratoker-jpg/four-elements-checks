extends "res://rts/tests/step4_test.gd"
# Review 98: probes of step4 (check_r98c <part>).
func test_cost():
	plants(8)
	plants(8,1)
	put(0,"workshop",cell("workshop"))
	for team in 2: for i in 40: sim.spawn_tank(team,["hunter","smoky",1,1],sim.field.settle(arena+Vector2(i%8*5.-20.,i/8*5.-10.+team*30.),2.),Vector2.RIGHT)
	run(.5)
	var cost=func():
		var took=0
		for i in 100:
			var t=Time.get_ticks_usec()
			works.veterans()
			took+=Time.get_ticks_usec()-t
		return took/100.
	var a:float=cost.call()
	late.free=true
	var b:float=cost.call()
	print("  units ",sim.units.size(),": works.veterans ",snappedf(a,1.)," us a step, without the question about the workshop ",snappedf(b,1.)," us")
	ok("the question about the workshop costs little",a-b<500.,"%.0f us a step"%(a-b))

func test_slow():
	plants(8)
	var r=put(0,"reactor",cell("reactor"))
	var f=beside(r,"factory",10.)
	var before:int=purse(0).used()
	var said=issue([f],{"type":"pace","to":-1})
	issue([r],{"type":"ignite"})
	run(1.)
	print("  slowed: ",said.reason," energy ",before," -> ",purse(0).used(),", speed ",works.tech.speed(f))
	ok("a slowed building does not get the whole drive for half the energy",works.tech.speed(f)<1.4)

func test_whole():
	var a=sim.spawn_tank(0,["hunter","railgun",1,1],arena,Vector2.RIGHT)
	var t=sim.spawn_tank(1,["titan","smoky",1,1],arena+Vector2(20,0),Vector2.LEFT)
	a.c.gun_half="railgun_whole"
	var fight=sim.fight
	var out=[]
	for warded in [false,true]:
		t.body.hp=t.body.max_hp
		if warded: late.ward.on[t.c]={"left":200.,"full":200.,"till":1e9}
		var line=[]
		for i in 3:
			var had:float=t.body.hp+(late.ward.on[t.c].left if late.ward.on.has(t.c) else 0.)
			fight.damage(t.body,50.,a.c)
			line.append(snappedf(had-t.body.hp-(late.ward.on[t.c].left if late.ward.on.has(t.c) else 0.),.1))
		late.ward.on.erase(t.c)
		out.append(line)
	print("  three shots for 50, bare hull and under the shield: ",out)
	ok("the bonus for a whole target is given once",out[1][1]<=50.01,str(out))
	# what a Titan gives back goes past the shield
	t.c.hull_half="titan_return"
	a.c.gun_half=""
	late.ward.on[a.c]={"left":200.,"full":200.,"till":1e9}
	var hull:float=a.body.hp
	fight.damage(t.body,50.,a.c)
	ok("what a Titan returns is taken by the shield first",a.body.hp>=hull-.01,"the hull lost %.1f, the shield %.1f"%[hull-a.body.hp,200.-late.ward.on[a.c].left])

# bot alone against a side that cannot die: does it find a place for the reactor, and what waits meanwhile
func test_place():
	for seed_ in [1,2,3]:
		await close()
		open("duel")
		late=works.late
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
		Senses.headless(sim)
		hq(1).full=1e9
		hq(1).hp_left=1e9
		var bot=Bot.join(sim,0,"medium",seed_)
		bot.cfg=bot.cfg.duplicate()
		bot.cfg.all_in=1e9
		purse(0).tier=3
		rich(0,1500.,300.)
		var none=[0,0,0,0.,0.]         # refusals, blasts, own tanks near the blast, seconds the household waits for it, seconds of T3
		var hurt=[]
		late.event.connect(func(team,what,u):
			if team==0 and what=="blast":
				none[1]+=1
				hurt.append(sim.units_of(0).filter(func(v): return v.combat() and v.pos().distance_to(u.at)<16.).size()))
		var lit=[0]
		late.event.connect(func(team,what,_u): if team==0 and what=="ignited": lit[0]+=1)
		var was=0.
		var till=sim.clock+900.
		var tick=0
		while sim.clock<till and sim.winner<0:
			sim.step(.04)
			tick+=1
			var till_:float=bot.base.no_room.get("reactor",0.)
			if till_!=was:
				was=till_
				none[0]+=1
			if tick%25==0:
				none[4]+=1.
				if bot.base.next_type()=="reactor":
					none[3]+=1.
		print("  seed ",seed_,": no place found ",none[0]," times, waits for the reactor ",none[3]," s of ",none[4],", lit ",lit[0],", reactors blown ",none[1],", own tanks within 16 m of it ",hurt,", buildings ",sim.units_of(0).filter(func(u): return u.building()).map(func(u): return u.kind))
		ok("seed %d: the household is not held up for want of a place"%seed_,none[0]<=1 and none[3]<120.,"%s"%[none])

# four sides, one goes out with its reactor burning: RTS_MAP is set by the probe itself
func test_last():
	await close()
	world.queue_free()
	await process_frame
	map_name="crater"
	Match.forced=[]
	await stage()
	open("bare")
	late=works.late
	late.free=false
	plants(8,1)
	purse(1).tier=3
	rich(1,3000.,300.)
	var c=cell("reactor",1)
	var r=put(1,"reactor",c)
	var said=issue([r],{"type":"ignite"},false,1)
	run(1.)
	var u=sim.spawn_tank(0,["hunter","smoky",1,1],r.at+Vector2(9,0),Vector2.LEFT)
	var had:float=u.body.hp
	var h2=[false]
	late.event.connect(func(team,what,_u): if team==1 and what=="blast": h2[0]=true)
	sim.fall(hq(1))
	run(5.)
	ok("the probe itself: it burned, the match goes on, the reactor is gone",said.reason=="" and sim.winner<0 and not r.alive,"%s winner %d"%[said.reason,sim.winner])
	ok("a burning reactor of a side that is out harms nobody",u.alive and u.body.hp>=had-.01,"%.0f of %.0f left, blast %s"%[u.body.hp if u.alive else 0.,had,h2[0]])
