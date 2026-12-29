extends "res://rts/tests/t1fight.gd"
# Brief 217: the railgun against every other gun on the stand of 97d (ten against ten or 240 minerals a side, Страж M0;
# "wasp" for the mode: equal money and Raiders M0 on both sides, where the penetration of brief 226 still works),
# so what a change of the numbers of the railgun does to the pairs of T2 and T3 is seen. Arg: "<ten|money>.<tune>.<a>+<b>":
# the tune as in t1fight.gd. Prints only, changes no number of the game.
func go():
	var q=OS.get_cmdline_user_args()[0].split(".")
	tune=q[1]
	await stage()
	for gun in q[2].split("+"): await versus(gun,q[0])
	print("END PASS ",int(broken==0)," BAD ",broken)
	quit()

func hull_of(mode:String)->String: return "wasp" if mode=="wasp" else "hunter"

func versus(gun:String,mode:String):
	var won=[0,0,0]
	for i in 16:
		open("bare")
		aside()
		lay()
		if arena==Vector2.ZERO: find_arena()
		for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=(i/2)*1009+pair[1]+77
		var first=i%2
		var guns=["railgun",gun]
		var size=[10,10]
		if mode in ["money","wasp"]:
			var p=sim.econ.price
			for w in 2: size[w]=roundi(240./(p.hull[hull_of(mode)]+p.gun[guns[w]]))
		for team in 2:
			var w=0 if team==first else 1
			var dir=Vector2.RIGHT if team==0 else Vector2.LEFT
			for k in size[w]: sim.spawn_tank(team,[hull_of(mode),guns[w],0,0],arena-dir*(17.+k/5*4.)+Vector2(0,(k%5-2)*3.6),dir)
		for team in 2: issue(of_tanks(team),{"type":"attack_move","point":arena+(Vector2(14,0) if team==0 else Vector2(-14,0))},false,team)
		while fought(): sim.step(DT)
		spoilt(i)
		var worth=[0.,0.]
		for team in 2:
			var w=0 if team==first else 1
			for u in of_tanks(team): worth[w]+=u.body.hp/u.body.max_hp/size[w]
		var d=worth[0]-worth[1]
		won[0 if d>.02 else (1 if d<-.02 else 2)]+=1
		await close()
	print("  DATA ",JSON.stringify({"hull":hull_of(mode),"mute":true,"gun":gun,"mode":mode,"tune":tune,"won":won}))
