extends "res://rts/tests/kit.gd"
# Review 98, control: what defend.gd costs in a big fight. RTS_N: tanks a side
const Senses=preload("res://rts/senses.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	for n in [20,40,50]:
		open("sandbox" if false else "duel")
		Senses.headless(sim)
		var f:Vector2=hq(0).get_meta("front")
		var mid:Vector2=hq(0).at+f*34.
		var side=Vector2(-f.y,f.x)
		for team in 2:
			for i in n:
				var u=sim.spawn_tank(team,["hunter",["smoky","twins","railgun","vulcan"][i%4],1,1],sim.field.settle(mid+f*((-6. if team==0 else 10.)+(-1 if team==0 else 1)*(i/10)*5.)+side*(i%10-4.5)*5.,2.),Vector2.RIGHT if team==0 else Vector2.LEFT)
				if u:
					u.body.max_hp*=20.
					u.body.hp=u.body.max_hp
		issue(sim.units_of(1).filter(func(u): return u.combat()),{"type":"attack_move","point":hq(0).at+f*14.},false,1)
		run(3.)
		var part=sim.defend
		sim.parts.erase(part)
		var all=0
		var worst=0
		var calls=0
		var list=[]
		for i in 300:
			sim.step(DT)
			var t=Time.get_ticks_usec()
			part.step(DT)
			var took=Time.get_ticks_usec()-t
			all+=took
			if took>worst: worst=took
			if took>50: list.append(took)
			calls=maxi(calls,part.calls.size())
		list.sort()
		print("  ",n," a side: defend.step on the average ",all/300," us, one look in four tenths: middle ",list[list.size()/2] if list else 0," us, worst ",worst," us, strikers remembered ",calls,", sent ",part.sent)
		ok("%d a side: no step waits for it longer than 2 ms"%n,worst<2000,"%d us"%worst)
		await close()
	print("END PASS ",passed," BAD ",failed)
	quit()
