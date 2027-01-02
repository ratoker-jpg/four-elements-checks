extends "res://rts/tests/kit.gd"
# Native Match.defeat + Objects.apply/forsake on real pre-staged four-seat game state; no bots or match stepping.
# godot --headless --path . --script rts/tests/p22_ef03_test.gd
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	RulesMode.use("s")
	map_name="four"
	await stage()
	for each in [true,false]:
		await regression(each)
	world.queue_free()
	await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))
func regression(each:bool):
	var homes:Array=world.map.data.buildings.filter(func(q):return q.type=="hq").map(func(q):return int(q.team))
	homes.sort()
	if homes.size()!=4:
		ok("setup four HQ",false,str(homes))
		return
	var sides=[{"faction":"cyan","hq":homes[0],"ally":0},{"faction":"green","hq":homes[1],"ally":0},{"faction":"yellow","hq":homes[2],"ally":1},{"faction":"purple","hq":homes[3],"ally":2}]
	s=Session.new()
	root.add_child(s)
	s.start(world,"bare",0,sides)
	s.set_process(false)
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	sim.book.out.each=each
	var o=sim.objects
	# Pre-stage the actual effect entries through the native apply() and valid pad dictionaries.
	o.apply(2,"mark",0)
	o.apply(3,"mark",1)
	o.apply(2,"fury",2)
	o.add_pad(Vector2.ZERO,Vector2.ZERO)
	var p0=o.pads[-1]
	p0.owner=0;p0.holder=0;p0.hold=1.
	o.add_pad(Vector2(4,0),Vector2(4,0))
	var p1=o.pads[-1]
	p1.owner=1;p1.holder=1;p1.hold=1.
	var own:float=o.mult(2,"damage")
	ok("setup mark effects from both allied sides",is_equal_approx(o.mult(2,"exposed"),1.25) and is_equal_approx(o.mult(3,"exposed"),1.25))
	sim.hurt(sim.bases[0],1e9)
	ok("first side fell with ally alive, match continues",sim.lost[0] and not sim.lost[1] and sim.winner<0)
	ok("current individual elimination policy unchanged",is_equal_approx(o.mult(2,"exposed"),1. if each else 1.25) and (p0.owner==-1 if each else p0.owner==0))
	sim.hurt(sim.bases[1],1e9)
	ok("whole alliance gone, two other camps continue",sim.lost[0] and sim.lost[1] and not sim.lost[2] and not sim.lost[3] and sim.winner<0)
	ok("all departing sources removed from surviving camps",is_equal_approx(o.mult(2,"exposed"),1.) and is_equal_approx(o.mult(3,"exposed"),1.) and not o.effects.any(func(e):return e.by in [0,1]))
	ok("native cleanup clears eliminated holders/owners",p0.owner==-1 and p0.holder==-1 and p0.hold==0. and p1.owner==-1 and p1.holder==-1 and p1.hold==0.)
	ok("unrelated survivor effect preserved",is_equal_approx(o.mult(2,"damage"),own) and own>1.)
	sim.hurt(sim.bases[2],1e9)
	ok("native winner unchanged when final opponent falls",sim.winner==3)
	await close()
