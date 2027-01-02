extends "res://rts/tests/kit.gd"
# How long the birth of every machine and house takes, each three times: auto/run.ps1 births. The first one is what a player feels.
func _initialize(): go.call_deferred()
func one(title:String,what:Callable):
	var line="COST birth of %s, ms:"%title
	for i in 3:
		var t=Time.get_ticks_usec()
		what.call()
		var made=Time.get_ticks_usec()-t
		await process_frame
		line+=" %.1f"%(made/1000.)
		await process_frame
	print(line)
func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	open("duel")
	rich()
	sim.purses[0].plants=6
	var p=hq().at+hq().get_meta("front")*30.
	for k in ["harvester","builder"]: await one(k,func(): sim.spawn_worker(0,k,p,Vector2.DOWN))
	var made=[]
	for q in [["wasp","smoky"],["mammoth","thunder"],["viking","isida"]]: await one("%s+%s"%q,func(): made.append(sim.spawn_tank(0,[q[0],q[1],0,0],p,Vector2.DOWN)))
	for type in ["powerplant","separator","factory"]: 
		var free=[]
		for i in 3: free.append(cell(type,0,null,free))
		await one(type,func(): put(0,type,free.pop_back()))
	for part in ["hull","gun"]: await one("the next level, "+part,func():
		var u=made[0]
		u.xp=1e6
		works.upgrade(u,part))
	for q in made.slice(1,4): await one("wreck of a tank",func(): if q.alive: q.body.alive=false; sim.bury())
	for kind in ["separator","powerplant"]: await one("ruin of "+kind,func():
		var l=of(kind)
		if l: sim.hurt(l[0],1e9))
	await one("the table of the deposits",func(): world.map.lay_ores())
	await one("a new look of the deposits",func(): world.map.paint_ores())
	for d in works.deposits.list:
		if d.klass!="small": continue
		var t0=Time.get_ticks_usec()
		sim.stage.map.release(d.o)
		var t1=Time.get_ticks_usec()
		d.node.set_amount(0.)
		var t2=Time.get_ticks_usec()
		works.deposits.deplete(d)
		print("COST birth of small in pieces: ",t1-t0," ",t2-t1," ",Time.get_ticks_usec()-t2)
		break
	await one("release",func(): world.map.release(works.deposits.list.filter(func(d): return d.klass=="small")[-1].o))
	await one("split and crumble",func(): works.deposits.list.filter(func(d): return d.klass=="small")[-2].node.set_amount(0.))
	for klass in ["small","large","huge"]: await one("the end of a deposit, "+klass,func():
		for d in works.deposits.list:
			if d.klass==klass and not d.dead:
				works.deposits.deplete(d)
				break)
	works.costs.clear()
	run(1.)
	print("COST after the deposits: ",works.costs)
	for i in 40: sim.spawn_tank(0,["hunter","smoky",0,0],p+Vector2(i%8*4.,i/8*4.),Vector2.DOWN)
	var army=of("tank")
	for to in [Vector2(0,0),Vector2(-30,40),Vector2(60,-20)]: await one("an order to %d tanks to %s"%[army.size(),to],func(): issue(army,{"type":"move","point":to}))
	print("END births")
	quit()
