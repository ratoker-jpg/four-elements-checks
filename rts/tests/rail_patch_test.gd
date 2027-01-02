extends "res://rts/tests/kit.gd"
# Brief 427 and the owner's word of 2.01 on piercing, in a match: the Rail's damage factor is against tanks only (a building and a worker get what
# guns.json says), and the shares of its piercing shot are laid.

func _initialize(): go.call_deferred()

func go():
	await stage()
	open("duel")
	var base:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://guns.json")).types.railgun.levels[0]
	for u in sim.units.values().duplicate():
		if u.combat(): sim.forget(u)
	var target=hq(1)
	var from:Vector2=target.at-(target.at.normalized())*(target.half+12.)
	var rail=sim.spawn_tank(0,["hornet","railgun",0,0],from,from.direction_to(target.at))
	issue([rail],{"type":"attack","target":target})
	var c=rail.c
	var before:float=target.hp_left
	run(30.,func(): return c.shots>0)
	var took:float=before-target.hp_left
	var t=c.tank
	var share:float=t.falloff(c.m.p.distance_to(target.at))*sim.height_damage(c.m.p,target.at)
	ok("the rail shot the headquarters",c.shots==1,"%d shots"%c.shots)
	ok("a building gets the damage of guns.json, not the one against tanks",took>=base.damage_min*share*.9 and took<=base.damage_max*share*1.02,"took %.1f, guns.json %d-%d times %.2f"%[took,base.damage_min,base.damage_max,share])
	ok("the match lays the shares of the piercing shot",Tank.pierce.size()==3 and Tank.pierce[0]==1. and Tank.pierce[1]==.15 and Tank.pierce[2]==.05,str(Tank.pierce))
	var more:float=preload("res://rts/traits.gd").rule("t1_guns").set.railgun.damage[0]
	ok("the same rail hits a tank times %.2f"%more,absf(t.stats.damage_min-base.damage_min*more)<1e-6,"%.1f"%t.stats.damage_min)
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed else 0)
