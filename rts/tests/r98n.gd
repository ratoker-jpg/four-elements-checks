extends "res://rts/tests/kit.gd"
# Review 98, next: one long match with everything in it, a line of hashes. r98n "<map>.<preset>.<seed>.<seconds>.<side whose headquarters falls>.<when>"
const Lobby=preload("res://rts/ui/lobby.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
func _initialize(): go.call_deferred()
func go():
	var a=OS.get_cmdline_user_args()[0].split(".")
	map_name=a[0]
	await stage()
	var l=Lobby.new()
	for i in l.maps.size(): if l.maps[i].id==a[0]: l.map=i
	l.preset(a[1])
	for i in l.maps.size(): if l.maps[i].id==a[0]: l.map=i
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel",0,l.sides())
	s.set_process(false)
	sim=s.sim
	works=sim.works
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=int(a[2])*1009+pair[1]
	Senses.headless(sim)
	var bots=[]
	for k in sim.sides.size(): bots.append(Bot.join(sim,k,"medium",int(a[2])*10+k))
	var h:=0
	var next:=30.
	var built={}
	works.built.connect(func(u): built[u.kind]=built.get(u.kind,0)+1)
	var gates=[]
	for k in bots.size(): gates.append(0)
	var down=float(a[5]) if a.size()>5 else INF
	var late_fire=0
	var wall=Time.get_ticks_msec()
	while sim.clock<float(a[3]) and sim.winner<0:
		sim.step(.04)
		if sim.clock>=down:
			down=INF
			sim.hurt(sim.bases[int(a[4])],1e9)
			print("  T headquarters of ",a[4]," falls at ",snappedf(sim.clock,.1),", its posts ",sim.units_of(int(a[4])).filter(func(u): return u.kind in ["turret","radar","outpost"]).map(func(u): return u.kind))
		var row=[]
		for u in sim.units.values(): row.append([u.id,u.kind,u.pos(),u.hp(),u.order.type,u.xp,u.ups])
		for p in sim.purses: row.append([p.minerals,p.elements,p.tier])
		row.append([sim.comeback.level,sim.comeback.share,sim.rng.state,sim.fight.rng.state,sim.fleet.rng.state,sim.objects.pads.map(func(p): return p.owner)])
		h=hash([h,row])
		if sim.clock>=next:
			next+=30.
			for k in bots.size(): gates[k]=maxi(gates[k],sim.units_of(k).filter(func(u): return u.kind=="factory").size())
			print("  T %d %d units %d help %s"%[sim.clock,h,sim.units.size(),sim.comeback.level])
	print("  LAST %.2f winner %d hash %d tanks %s built %s most factories %s taken %d out %s recruits %s minutes %s"%[sim.clock,sim.winner,h,works.stats.map(func(q): return q.tanks),built,gates,sim.objects.log.size(),range(sim.sides.size()).map(func(k): return sim.out(k)),sim.comeback.recruits,(Time.get_ticks_msec()-wall)/60000.])
	print("END PASS 1 BAD 0")
	quit()
