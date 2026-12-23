extends "res://rts/tests/kit.gd"
# A long step laid over several frames (rts/match.gd lay()): auto/run.ps1 check_spread [same|clock|even|answer, comma separated], no picture needed.
#   same    a match of two against two with a hundred tanks and four bots is the same step after step, whatever the frames
#   clock   after a long frame the match catches up a piece a frame, and never lags behind the clock
#   even    machines and shells are drawn at an even speed
#   answer  how soon a machine starts after an order, laid out and as before
const Senses=preload("res://rts/senses.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const KITS=[["viking","twins"],["hunter","smoky"],["wasp","smoky"],["hunter","freeze"],["titan","thunder"],["hornet","railgun"],["viking","flamethrower"],["mammoth","vulcan"],["viking","isida"],["dictator","ricochet"],["hunter","shotgun"]]
class Probe extends RefCounted:      # the last part of a step: the print of everything after it
	var sim
	var chain=0
	var line=[]
	func step(_dt:float):
		var all=[chain]
		for u in sim.units.values(): all.append([u.id,u.team,u.pos(),u.hp(),u.xp,u.order.type,u.body.turret.rotation if u.c else 0,u.body.rotation if u.c else 0])
		chain=hash([all,sim.rng.state,sim.fleet.rng.state,sim.fight.rng.state])
		line.append(chain)
func _initialize(): go.call_deferred()
func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	var parts=Array(args[0].split(",")) if args else ["same","clock","even","answer"]
	if "same" in parts: await same()
	if parts.any(func(p): return p!="same"):
		map_name="duel"
		await stage()
		if "clock" in parts: await clock()
		if "even" in parts: await even()
		if "answer" in parts: await answer()
	print("END PASS ",passed," BAD ",failed)
	quit()

# ---------- the same match ----------
func same():
	map_name="four"
	var lobby=Lobby.new()
	lobby.preset("2x2")
	for i in lobby.maps.size(): if lobby.maps[i].id==map_name: lobby.map=i
	var sides=lobby.sides()
	world=World.new()
	world.map_name=map_name
	world.crew=sides.map(func(q): return q.faction)
	root.add_child(world)
	await world.build()
	var lines=[]
	var titles=["whole steps","120 frames a second","60 frames","uneven frames, some of 45 ms","30 frames"]
	for way in titles.size():
		s=Session.new()
		root.add_child(s)
		s.start(world,"duel",0,sides.duplicate(true))
		s.set_process(false)
		sim=s.sim
		Senses.headless(sim)
		for team in sides.size(): Bot.join(sim,team,"medium",7+team,["rush","economy","tech"][team%3])
		for team in sides.size():
			var out=Vector2.from_angle(TAU*team/sides.size()+.6)
			var side=out.orthogonal()
			for i in 25:
				var k=KITS[i%KITS.size()]
				var u=sim.spawn_tank(team,[k[0],k[1],1,1],sim.field.settle(out*(16.+5.*(i/5))+side*((i%5)-2.)*4.4,4.),-out)
				if u: issue([u],{"type":"attack_move","point":sim.field.settle(Vector2.ZERO,4.)},false,team)
		var probe=Probe.new()
		probe.sim=sim
		sim.parts.append(probe)
		sim.spread=true
		var dice=RandomNumberGenerator.new()
		dice.seed=5
		while probe.line.size()<450:
			if way==0: sim.step(sim.length())
			else: sim.ride([0.,1./120.,1./60.,.045 if dice.randf()<.03 else dice.randf_range(.006,.012),1./30.][way])
		lines.append(probe.line.slice(0,450))
		print("  ",titles[way],": machines and houses ",sim.units.size(),", clock ",snappedf(sim.clock,.01))
		s.finish()
		await process_frame
		await process_frame
	for way in range(1,titles.size()):
		var at=-1
		for i in 450: if lines[way][i]!=lines[0][i]:
			at=i
			break
		ok("two against two, a hundred tanks: "+titles[way]+" give the match of whole steps",at<0,"450 steps" if at<0 else "parts at step %d"%at)
	world.queue_free()
	await process_frame

# ---------- a big quiet battle ----------
func crowd(spread_:bool):
	open("bare")
	sim.fleet.water.road.on=false
	sim.spread=spread_
	for i in 50: sim.spawn_tank(0,["wasp","smoky",1,1],Vector2(-40.+i%8*5.,60.+i/8*5.),Vector2.DOWN)
func pieces()->int: return sim.ticks*sim.PARTS+(sim.part-sim.PARTS if sim.part>0 else 0)
func clock():
	crowd(true)
	var due=0.
	var most=0
	var behind=0.
	for i in 600:
		var long:=i%120==60
		var dt:=.05 if long else 1./120.
		due+=dt
		var from=pieces()
		sim.ride(dt)
		if i>60: most=maxi(most,pieces()-from)
		behind=maxf(behind,due-sim.clock)
	ok("after a frame of 50 ms no frame carries more than two or three pieces of a step",most<=3,"%d at the most"%most)
	ok("and the match is not left behind: a frame and two steps at the most, then even with the clock",behind<.12 and due-sim.clock<sim.tick+.001,"%.3f s at the worst, %.3f at the end"%[behind,due-sim.clock])
	for ms in [25.,33.4,45.,70.]:
		due=0.
		var start=sim.clock
		for i in 200:
			due+=ms*.001
			sim.ride(ms*.001)
		ok("frames of %d ms on and on: the match keeps up"%int(ms),absf(due-(sim.clock-start))<.1,"%.3f s behind"%(due-(sim.clock-start)))
	await close()

# ---------- the drawing ----------
func driver(): return sim.spawn_tank(0,["hunter","smoky",1,1],Vector2(4,-62),Vector2.DOWN)
func even():
	for uneven in [false,true]:
		for fps in [144.,120.,100.,60.]:
			crowd(true)
			sim.blind=false
			var u=driver()
			s.cam.look_at_point(Vector2(0,-45),true)
			s.cam.size=60.
			s.cam.place()
			issue([u],{"type":"move","point":Vector2(4,-20)})
			var dice=RandomNumberGenerator.new()
			dice.seed=3
			var was=Vector3.INF
			var last=0.
			var worst=0.
			for i in int(4.*fps):
				var dt:float=1./fps*(dice.randf_range(.8,1.2) if uneven else 1.)
				sim.ride(dt)
				var p:Vector3=u.body.position
				if i>2.*fps:
					var v=p.distance_to(was)/dt
					if last>0.: worst=maxf(worst,absf(v-last)/maxf(3.,v))
					last=v
				was=p
			ok("a big battle, %s%d frames a second: a tank glides evenly"%["uneven " if uneven else "",fps],worst<.12,"largest jump of speed between two frames %.1f %%, speed %.1f"%[worst*100.,last])
			sim.blind=true
			await close()
	for big in [false,true]:
		for fps in [144.,120.,60.]:
			var got=await shells(fps,big)
			ok("%s, %d frames a second: a shell flies evenly"%["a big battle" if big else "a small one",fps],got[0]<.15 and got[1]>5,"off its even way by %.0f %% of a frame at the most, frames %d"%[got[0]*100.,got[1]])

func shells(fps:float,big:bool)->Array:
	if big: crowd(true)
	else: open("bare")
	sim.blind=false
	var a=sim.spawn_tank(0,["hunter","ricochet",1,1],Vector2(4,-62),Vector2.DOWN)
	var b=sim.spawn_tank(1,["mammoth","vulcan",1,1],Vector2(4,-40),Vector2.UP)
	b.body.max_hp=1e7
	b.body.hp=1e7
	b.seen_hp=1e7
	issue([a],{"type":"attack","target":b})
	var flights={}
	var nodes=[]
	var way:float=a.body.stats.projectile_speed/fps
	for i in int(6.*fps):
		sim.ride(1./fps)
		for q in sim.fight.shots:
			if not q.has("node"):
				q.node=Node3D.new()      # stands in for the picture of it
				root.add_child(q.node)
				nodes.append(q.node)
				q.path=[]
				flights[flights.size()]=q
			elif q.has("was") and q.left==int(Tank.rules.bounces): q.path.append(q.node.global_position)
	var worst=0.
	var n=0
	for f in flights.values():
		var gone:=0                             # frames on its way: the first one is cut by the muzzle
		for i in range(1,f.path.size()):
			var far:float=(f.path[i]-f.path[i-1]).dot(f.d)
			if gone or absf(far)>.01: gone+=1
			if gone<2: continue
			worst=maxf(worst,absf(far-way)/way)
			n+=1
	for q in nodes: q.queue_free()
	sim.blind=true
	await close()
	return [worst,n]

# ---------- the answer to an order ----------
func answer():
	var got=[]
	for spread_ in [false,true]:
		var sum=0.
		var worst=0.
		for phase in 12:
			crowd(spread_)
			sim.blind=false
			var u=driver()
			s.cam.look_at_point(Vector2(0,-45),true)
			s.cam.size=60.
			s.cam.place()
			for i in 120+phase*3: sim.ride(1./120.)
			var heard=[false]
			sim.orders.issued.connect(func(_t,_l,_o,_q): heard[0]=true)
			var from:Vector3=u.body.position
			var faced:Vector3=u.body.basis.z
			issue([u],{"type":"move","point":Vector2(4,-20)})
			if not heard[0]: failed+=1
			var t=0.
			# it turns to the road first, so a turn of a third of a degree is a start as well
			while u.body.position.distance_to(from)<.02 and u.body.basis.z.angle_to(faced)<.006 and t<2.:
				sim.ride(1./120.)
				t+=1./120.
			sum+=t/12.
			worst=maxf(worst,t)
			sim.blind=true
			await close()
		got.append([sum,worst])
		print("  ","laid out" if spread_ else "as before",": from the order to the first movement on the screen ",roundi(sum*1000.)," ms on the average, ",roundi(worst*1000.)," at the most")
	ok("the marker and the voice hear of an order at once, a machine starts no more than 30 ms later than before",got[1][0]-got[0][0]<.03,"%d ms later"%roundi((got[1][0]-got[0][0])*1000.))
