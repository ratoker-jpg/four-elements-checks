extends "res://rts/tests/economy_test.gd"
# The warning about the last worker stays on the line while other words arrive. No match, no combat steps.
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	await stage()
	RulesMode.use("s")
	open("bare")
	for u in of("harvester")+of("builder"): sim.fall(u)
	sim.clock+=20.
	var h=sim.spawn_worker(0,"harvester",hq().at+Vector2(15,0),Vector2.RIGHT)
	var b=sim.spawn_worker(0,"builder",hq().at+Vector2(20,0),Vector2.RIGHT)
	var hp=h.pos()
	var bp=b.pos()
	sim.hurt(h,h.hp_left+1.)
	sim.note_at=Vector2(9,8)
	sim.note.emit(0,"ordinary simulation note")
	var line:String=s.ui.words()
	ok("a note does not erase the loss",line.contains("Последний сборщик погиб") and line.contains("ordinary simulation note") and s.ui.message_at==hp,line)
	sim.hurt(b,b.hp_left+1.)
	s.controls.note.emit("ordinary control note")
	line=s.ui.words()
	ok("both losses and the newest note",line.contains("Последний сборщик погиб") and line.contains("Последний строитель погиб") and line.contains("ordinary control note") and s.ui.message_at==bp,line)
	sim.clock+=6.01
	s.controls.note.emit("later note")
	line=s.ui.words()
	ok("six seconds later the line is free again",line=="later note" and s.ui.message_at==Vector2.INF,line)
	await close()
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(0 if failed==0 else 1)
