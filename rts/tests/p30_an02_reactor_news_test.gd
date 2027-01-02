extends "res://rts/tests/economy_test.gd"
# Controlled native fixture: no full game.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	await stage()
	RulesMode.use("s")
	open("bare")
	var hud=preload("res://rts/ui/hud.gd").new()
	hud.session=s
	var shown=[true]
	sim.sight=func(_team,_u): return shown[0]
	var r=put(1,"reactor",works.build.cell_of(hq(1).at+Vector2(14,0)))
	var d=works.late.drive
	ok("native first ignition",d.ignite(r)=="")
	hud.rivals_fire()
	hud.rivals_fire()
	ok("visible first cycle once",hud.news.size()==1)
	shown[0]=false
	d.stop_cycle(r)
	hud.rivals_fire()
	sim.clock=d.ready_at[1]+.01
	ok("native hidden next ignition",d.ignite(r)=="")
	hud.rivals_fire()
	shown[0]=true
	hud.rivals_fire()
	ok("unseen inactive state does not rearm",hud.news.size()==1)
	d.stop_cycle(r)
	hud.rivals_fire()
	sim.clock=d.ready_at[1]+.01
	ok("native next visible ignition",d.ignite(r)=="")
	hud.rivals_fire()
	hud.rivals_fire()
	ok("visible inactive rearmed same id exactly once",hud.news.size()==2)
	for key in ["root","resources","corner","groups","care","minimap","card","actions","lab","pace","fit","goals","places","works","alarm","warning","boom","message","mode","hint","podium"]:
		var node=hud.get(key)
		if is_instance_valid(node): node.free()
	for chip in hud.dones:
		if is_instance_valid(chip): chip.free()
	hud.free()
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(0 if failed==0 else 1)
