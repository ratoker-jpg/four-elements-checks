extends "res://rts/tests/hardbot_test.gd"
var v:=0
func apply():
	Tank.probe240=(1 if v in [2,3] else 0)+(2 if v==4 else 0)
	if v in [1,3]:
		sim.fight.aim=sim.fight.aim.duplicate()
		sim.fight.aim.keep=0.
		sim.fight.aim.hold=0.
func begin(seed_:=1):
	super(seed_)
	apply()
func go():
	v=int(OS.get_cmdline_user_args()[0])
	await stage()
	await check_focus()
	print("END PASS ",passed," BAD ",failed)
	quit()
