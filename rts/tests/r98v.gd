extends "res://rts/tests/kit.gd"
# Review 98: the drawings of the perks. Everything warmed? Does the ground forget the match before?
const Perks=preload("res://rts/perk_parts.gd")
func _initialize(): go.call_deferred()
func go():
	await stage()
	var names=Perks.files().map(func(f): return f.get_file().trim_suffix(".png")).filter(func(f): return not f.ends_with("_k"))
	var cast=Perks.warm(world,"green")
	var cold=names.filter(func(f): return not Perks.forms.has(f))
	ok("every drawing on every model is made ready behind the curtain",names.size()>=12 and cold.is_empty(),"%d drawings, cold %s"%[names.size(),cold])
	for t in cast: t.free()
	# what a match can still ask for: any perk, model and level, a side that was not warmed
	var made=Perks.forms.size()
	var worst=0
	for id in Perks.all():
		var of=Perks.owner(id)
		var hull=of in ["viking","titan","wasp"]
		for m in 4:
			var t=Tank.new()
			world.add_child(t)
			t.setup(of if hull else "hunter","thunder" if hull else of,"purple",m,m)
			var from=Time.get_ticks_usec()
			Perks.on(t,id)
			worst=maxi(worst,Time.get_ticks_usec()-from)
			t.free()
	ok("nothing new is built afterwards, for another side either",Perks.forms.size()==made,"%d and %d, the longest dressing %.1f ms"%[made,Perks.forms.size(),worst/1000.])
	var ears=[]
	for n in 4:
		open("duel")
		Perks.listen(sim)
		works.tech.free=false
		works.tech.learn(0,"viking_ram")
		run(.2)
		var u=sim.spawn_tank(0,["viking","railgun",1,1],hq(0).at+Vector2(14,0),Vector2.RIGHT)
		await process_frame
		ears.append([world.child_entered_tree.get_connections().size(),Perks.of(u.body)])
		sim.spawn_tank(0,["viking","railgun",1,1],hq(0).at+Vector2(0,14),Vector2.RIGHT)      # and the match ends in this very frame
		await close()
	ok("four matches on one ground: one listener, the paint is on",ears.all(func(q): return q[0]==1 and q[1]==["viking_ram"]) and world.child_entered_tree.get_connections().is_empty(),str(ears))
	await world.change("canyon")
	open("duel")
	Perks.listen(sim)
	run(.2)
	await close()
	ok("and after another map none is left",world.child_entered_tree.get_connections().is_empty())
	print("END PASS ",passed," BAD ",failed)
	quit()
