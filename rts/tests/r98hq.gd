extends "res://rts/tests/economy_test.gd"
# Review 98, hq_calm 39177e9. "fire" real guns at the headquarters of either side; "poke" single hits; "war.<map>.<preset>.<seed>.<seconds>" bots
const Lobby=preload("res://rts/ui/lobby.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Senses=preload("res://rts/senses.gd")
func go():
	var a=OS.get_cmdline_user_args()[0].split(".")
	if a[0]=="war":
		map_name=a[1]
		await stage()
		war(a[2],int(a[3]),float(a[4]))
		await close()
	else:
		await stage()
		open("duel")
		Senses.headless(sim)
		sim.drones.on=true
		call(a[0]+"_")
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit()
func fire_():
	var wait=[[],[]]
	for gun in ["smoky","railgun","vulcan","flamethrower","freeze","isida","twins","ricochet","thunder"]:
		for foe in 2:
			var home=hq(1-foe)
			home.hp_left=home.full
			var front:Vector2=home.get_meta("front")
			var u=sim.spawn_tank(foe,["mammoth",gun,0,0],home.at+front*17.,-front)
			if u==null:
				ok("fire: "+gun+" stands",false)
				continue
			run(1.)
			issue([u],{"type":"attack","target":home},false,foe)
			var was=home.hp_left
			var hits=0
			var early=0
			var least=INF
			var last=-1e9          # the moment the strength really fell, not the end of the shooting
			var t=0.
			while t<40. and home.hp_left>home.full*.5:
				sim.step(DT)
				t+=DT
				if home.hp_left<was-.00001:
					hits+=1
					last=sim.clock
				if home.hp_left>was+.0001:
					least=minf(least,sim.clock-last)
					if sim.clock-last<29.95: early+=1
				was=home.hp_left
			var shot=home.full-home.hp_left
			var stood_=u.pos().distance_to(home.at)
			if sim.units.has(u.id): sim.fight.damage(u.body,1e9,null)
			var from=-1.
			t=0.
			was=home.hp_left
			while t<90. and from<0.:
				sim.step(DT)
				t+=DT
				if home.hp_left<was-.00001: last=sim.clock
				if home.hp_left>was+.0001: from=sim.clock-last
				was=home.hp_left
			wait[foe].append(snappedf(from,.1))
			ok("fire: %s of side %d at the headquarters"%[gun,foe],hits>0 and early==0 and from>=29.95,"%d hits, %.0f taken, mended too early %d times, while the tank was there soonest after %.1f s, then %.1f s after the last hit, it stood at %.0f m"%[hits,shot,early,least,from,stood_])
			run(3.)
	print("  waits, side 0 shooting ",wait[0]," side 1 shooting ",wait[1])
func poke_():
	for side in 2:
		var home=hq(side)
		home.hp_left=home.full*.5
		for i in 6:
			sim.hurt(home,5.)
			var low=home.hp_left
			run(29.)
			ok("poke: side %d, a hit every 29 s, nothing comes back"%side,home.hp_left==low)
		run(15.)
		ok("poke: side %d, then the mending is on"%side,sim.drones.of(side).any(func(d): return d.mending and d.target==home))
		sim.hurt(home,5.)
		var low=home.hp_left
		run(29.9)
		ok("poke: side %d, one more hit stops it at once and for 30 s"%side,home.hp_left==low)
		home.hp_left=home.full
		var plant=put(side,"powerplant",cell("powerplant",side))
		run(1.)
		sim.hurt(plant,300.)
		var low_=plant.hp_left
		var t=run(40.,func(): return plant.hp_left>low_)
		ok("poke: side %d, another house still waits 6 s"%side,t>=5.99 and t<15.,"%.1f s"%t)
# A real match of bots: whatever heals the headquarters, it is never within 30 s of a hit.
func war(preset:String,seed_:int,seconds:float):
	var l=Lobby.new()
	for i in l.maps.size(): if l.maps[i].id==map_name: l.map=i
	l.preset(preset)
	for i in l.maps.size(): if l.maps[i].id==map_name: l.map=i
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel",0,l.sides())
	s.set_process(false)
	sim=s.sim
	works=sim.works
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=seed_*1009+pair[1]
	Senses.headless(sim)
	var n=sim.sides.size()
	for k in n: Bot.join(sim,k,"medium",seed_*10+k)
	var bases=sim.bases.duplicate()
	var was=bases.map(func(b): return b.hp_left)
	var last=bases.map(func(b): return -1e9)
	var lost=[]
	var back=[]
	var near=[]
	var early=[]
	var least=INF
	for k in n:
		lost.append(0.)
		back.append(0.)
		near.append(0.)
	while sim.clock<seconds and sim.winner<0:
		sim.step(.04)
		for k in n:
			var b=bases[k]
			if b==null or not b.alive: continue
			var d:float=b.hp_left-was[k]
			was[k]=b.hp_left
			if d<-.0001:
				lost[k]-=d
				last[k]=sim.clock
			elif d>.0001:
				back[k]+=d
				var since:float=sim.clock-last[k]
				least=minf(least,since)
				if since<29.95: early.append([k,snappedf(sim.clock,.1),snappedf(since,.1)])
				if sim.units.values().any(func(u): return u.combat() and sim.hostile(k,u.team) and u.pos().distance_to(b.at)<40.): near[k]+=.04
	print("  WAR %s %s %d: ended %.0f s, winner %d, taken from headquarters %s, given back %s, seconds of mending with a foe within 40 m %s, soonest %.1f s after a hit"%[map_name,preset,seed_,sim.clock,sim.winner,lost.map(func(v): return roundi(v)),back.map(func(v): return roundi(v)),near.map(func(v): return snappedf(v,.1)),least])
	ok("war %s %s %d: never mended within 30 s of a hit"%[map_name,preset,seed_],early.is_empty() and lost.max()>0.,str(early.slice(0,4)))
# Why does the flamethrower of side 0 stand still? Alone first, then after another tank has died there, then from other places.
func flame_():
	for how in ["alone","after","left","right","far"]:
		for foe in 2:
			var home=hq(1-foe)
			home.hp_left=home.full
			var front:Vector2=home.get_meta("front")
			if how=="after":
				var w=sim.spawn_tank(foe,["mammoth","vulcan",0,0],home.at+front*17.,-front)
				run(1.)
				issue([w],{"type":"attack","target":home},false,foe)
				run(40.)
				sim.fight.damage(w.body,1e9,null)
				run(35.)
			var at=home.at+front.rotated({"left":-.6,"right":.6}.get(how,0.))*(30. if how=="far" else 17.)
			var u=sim.spawn_tank(foe,["mammoth","flamethrower",0,0],at,-front)
			run(1.)
			var r=issue([u],{"type":"attack","target":home},false,foe)
			var row=[]
			for i in 8:
				run(5.)
				row.append("%.0f s %s %.1f m %s"%[i*5.+5.,u.order.type,u.pos().distance_to(home.at),snappedf(home.full-home.hp_left,1.)])
			print("  FLAME %s side %d from %s home %s half %.1f range %s answer %s: %s"%[how,foe,u.pos().snappedf(.1),home.at.snappedf(.1),home.half,u.body.stats.get("range"),str(r).left(80),row])
			ok("flame: %s, side %d burns it"%[how,foe],home.hp_left<home.full)
			sim.fight.damage(u.body,1e9,null)
			run(12.)
