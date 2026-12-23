extends "res://rts/tests/kit.gd"
# Review 98, comeback: what was earned under help stays, nothing is given twice, and percents live with a new level
func _initialize(): go.call_deferred()
func go():
	await stage()
	open("bare")
	var back=sim.comeback
	var u=sim.spawn_tank(0,["hunter","smoky",0,0],Vector2(0,0),Vector2.RIGHT)
	var a=sim.spawn_tank(0,["hunter","smoky",0,0],Vector2(12,0),Vector2.RIGHT)
	back.level[0]=1
	back.on=false
	var mods=func(t): return [t.body.hull_mod,t.body.turret_mod]
	u.xp=5000.
	run(.3)
	ok("T1 under help: four levels to take",works.pending(u)==4,"%d, xp %d"%[works.pending(u),int(u.xp)])
	back.level[0]=0
	run(.3)
	ok("the help is gone, the four stay",works.pending(u)==4,str(works.pending(u)))
	a.xp=5000.
	run(.3)
	ok("who earned nothing under help has the usual two",works.pending(a)==2,str(works.pending(a)))
	for i in 8: for part in ["hull","gun"]: works.upgrade(u,part)
	ok("all four taken, no fifth",mods.call(u)==[2,2] and works.pending(u)==0,str(mods.call(u)))
	u.xp+=9000.
	run(.3)
	ok("then nothing more until the level of the headquarters lets it",works.pending(u)==0,str(works.pending(u)))
	purse(0).tier=3
	run(.3)
	u.xp+=9000.
	run(.3)
	for i in 8: for part in ["hull","gun"]: works.upgrade(u,part)
	ok("on T3 it goes on to M3",mods.call(u)==[3,3],"%s, pending %d"%[mods.call(u),works.pending(u)])
	# on and off many times: nothing piles up
	purse(0).tier=1
	for i in 6:
		back.level[0]=(i+1)%2
		a.xp+=400.
		run(.2)
	for i in 8: for part in ["hull","gun"]: works.upgrade(a,part)
	ok("help flickers: still not over M2 on T1",mods.call(a).max()<=2,str(mods.call(a)))
	print("END PASS ",passed," BAD ",failed)
	quit()
