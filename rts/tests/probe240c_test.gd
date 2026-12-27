extends "res://rts/tests/control_test.gd"
var v:=0
func apply():
	Tank.probe240=(1 if v in [2,3] else 0)+(2 if v==4 else 0)
	if v in [1,3]:
		sim.fight.aim=sim.fight.aim.duplicate()
		sim.fight.aim.keep=0.
		sim.fight.aim.hold=0.
func open(kind:String):
	super(kind)
	apply()
func go():
	v=int(OS.get_cmdline_user_args()[0])
	world=World.new()
	root.add_child(world)
	await world.build()
	for name in ["start","refusals","queue","groups","picking","mouse","camera","through","pace","hold","attack_move","attack","cliff","stop","patrol","bridge","death"]:
		open("duel" if name in ["start"] else ("sandbox" if name in ["picking","groups"] else "bare"))
		if arena==Vector2.ZERO: find_arena()
		call("test_"+name)
		s.finish()
		await process_frame
	print("END PASS ",passed," BAD ",failed)
	quit()
