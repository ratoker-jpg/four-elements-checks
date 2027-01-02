extends "res://rts/tests/kit.gd"
# Real native Isida worker tend() with pre-staged partial stream reserve. No bots or game combat.
# godot --headless --path . --script rts/tests/p22_ef01_test.gd
const RulesMode=preload("res://rts/rules_mode.gd")
func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()
func go():
	RulesMode.use("s")
	map_name="duel"
	await stage()
	open("bare")
	await regression()
	await close()
	world.queue_free()
	await process_frame
	RulesMode.use("")
	print("END PASS ",passed," BAD ",failed)
	quit(int(failed>0))
func place(x:float)->Vector2:
	var f:Vector2=hq().get_meta("front")
	return hq().at+f*30.+Vector2(-f.y,f.x)*x
func regression():
	var medic=sim.spawn_tank(0,["wasp","isida",0,0],place(0.),Vector2.RIGHT)
	var w=sim.spawn_worker(0,"harvester",place(6.),Vector2.RIGHT)
	if medic==null or w==null:
		ok("setup medic and worker",false)
		return
	w.job.auto=false
	w.hp_left=w.full*.4
	var t=medic.body
	var c=medic.c
	var original:float=w.hp_left
	# Establish the actual native aim gate with a full reserve, without moving the pre-staged units.
	for i in 180:
		t.reserve=1.
		t.empty_lock=false
		sim.fight.tend(c,w,DT)
		if w.hp_left>original+.0001: break
	ok("pre-staged native worker beam is active",w.hp_left>original+.0001)
	if w.hp_left<=original+.0001: return
	var rate:float=t.stats.heal_per_sec
	var drain:float=float(t.stats.get("energy_drain",t.stats.energy_drain_heal))/float(t.stats.energy_capacity)
	w.hp_left=original
	t.reserve=drain*DT*.25
	t.empty_lock=false
	var expected:=rate*DT*.25
	sim.fight.tend(c,w,DT)
	var actual:float=w.hp_left-original
	ok("short reserve is fully consumed",t.empty_lock and absf(t.reserve)<.000001,str(t.reserve))
	ok("worker healing uses only actual active stream duration",absf(actual-expected)<.0001,"expected %.6f actual %.6f"%[expected,actual])
	# Same aligned state, full-duration control.
	w.hp_left=original
	t.reserve=1.
	t.empty_lock=false
	sim.fight.tend(c,w,DT)
	ok("full reserve still heals normal full tick",absf(w.hp_left-original-rate*DT)<.0001)
