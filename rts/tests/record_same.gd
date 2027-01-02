extends SceneTree
# Brief 424: one match of computers played with a record of it and without one comes to the same to the last shot.
#   godot --headless --path . --script rts/tests/record_same.gd -- <replay to write, or "none"> <seed> <seconds> [map] [levels, "hard,hard"] [allies, "0,0,1,1"]
# Run it twice and compare the lines SAME: every half minute a print of everything that stands, of the money and of the dice.
const World=preload("res://rts/world.gd")
func _initialize(): go.call_deferred()
func go():
	var args:=OS.get_cmdline_user_args()
	var map:String=args[3] if args.size()>3 else "duel"
	var levels:PackedStringArray=(args[4] if args.size()>4 else "hard,hard").split(",")
	var allies:PackedStringArray=(args[5] if args.size()>5 else "0,1,2,3").split(",")
	preload("res://rts/rules_mode.gd").use("c")
	var world=World.new()
	world.map_name=map
	root.add_child(world)
	await world.build()
	var s=load("res://rts/session.gd").new()
	root.add_child(s)
	var sides:=[]
	var homes:Array=world.map.data.buildings.filter(func(q): return q.type=="hq").map(func(q): return int(q.team))
	homes.sort()
	for n in levels.size(): sides.append({"faction":["green","purple","cyan","yellow"][n],"hq":homes[n],"ally":allies[n].to_int()})
	s.start(world,"duel",0,sides)
	s.set_process(false)
	s.cam.edge_scroll=false
	var sim=s.sim
	for pair in [[sim.rng,0],[sim.fleet.rng,1],[sim.fight.rng,2]]: pair[0].seed+=args[1].to_int()*1009+pair[1]
	load("res://rts/senses.gd").headless(sim)
	for team in levels.size(): load("res://rts/bot/bot.gd").join(sim,team,levels[team],args[1].to_int(),"")
	var tape=null
	var log_=null
	if args[0]!="none":
		tape=load("res://rts/replay/recorder.gd").attach(sim,args[0],"боты",Array(levels))
		log_=load("res://rts/replay/log.gd").attach(sim,args[0],"боты",Array(levels))
	var t0:=Time.get_ticks_msec()
	var next:=0.
	while sim.clock<args[2].to_float() and sim.winner<0:
		sim.step(.04)
		if sim.clock<next: continue
		next+=30.
		var out:=PackedStringArray()
		var ids:Array=sim.units.keys()
		ids.sort()
		for id in ids:
			var u=sim.units[id]
			out.append("%d %s %d %.4f %.4f %.3f"%[id,u.kind,u.team,u.pos().x,u.pos().y,u.body.hp if u.c else u.hp_left])
		for p in sim.purses: out.append("%.3f %.3f %d"%[p.minerals,p.elements,p.tier])
		for r in [sim.rng,sim.fleet.rng,sim.fight.rng]: out.append(str(r.state))
		for i in sim.objects.pads.size():
			var p=sim.objects.pads[i]
			print("PAD %.2f %d '%s' owner %d holder %d shut %.0f buffs %s"%[sim.clock,i,p.buff,p.owner,p.holder,maxf(0.,p.wait),sim.objects.effects.map(func(e): return "%d:%s %.0f"%[e.team,e.buff,e.left])])
		print("SAME %.2f units %d %s"%[sim.clock,ids.size(),"\n".join(out).md5_text()])
	print("INFO played %.1f s in %.1f s, winner %d, recording %.2f s"%[sim.clock,(Time.get_ticks_msec()-t0)/1000.,sim.winner,tape.spent/1e6 if tape else 0.])
	if tape: tape.finish()
	if log_: log_.finish()
	s.finish()
	await process_frame
	quit()
