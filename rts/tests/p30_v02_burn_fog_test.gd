extends "res://rts/tests/kit.gd"
# Native effect on actual HQs; controlled sight, no match simulation/render assertion.
const Burn=preload("res://rts/burn.gd")

func _initialize():
	create_timer(200.,true,false,true).timeout.connect(func(): quit(1))
	go.call_deferred()

func effect(u):
	var b=Burn.new()
	sim.add_child(b)
	b.start(u,sim)
	b.set_process(false)
	return b

func go():
	await stage()
	open("duel")
	var other=hq(1)
	var own_hq=hq(0)
	var blocked=[false]
	sim.eyes_open=false
	sim.sight=func(_team,_u): return not blocked[0]
	var b=effect(other)
	var a=effect(own_hq)
	other.hp_left=other.full*.4
	b._process(.05)
	ok("visible smoke below half, no flame",b.visible and b.cloud.visible_instance_count==18 and not b.light.visible)
	blocked[0]=true
	var old_clock=b.clock
	other.hp_left=other.full*.2
	b._process(.05)
	ok("hidden damage cannot spawn smoke or light",not b.visible and b.cloud.visible_instance_count==0 and not b.light.visible and b.clock==old_clock)
	own_hq.hp_left=own_hq.full*.2
	a._process(.05)
	ok("own smoke and fire unaffected",a.visible and a.light.visible and a.cloud.visible_instance_count==40)
	blocked[0]=false
	b._process(.05)
	ok("real current severe damage appears after sight restored",b.visible and b.light.visible and b.cloud.visible_instance_count==40)
	blocked[0]=true
	sim.paused=true
	b._process(.05)
	ok("effect hidden even when view changes while paused",not b.visible and not b.light.visible and b.cloud.visible_instance_count==0)
	sim.paused=false
	sim.eyes_open=true
	b._process(.05)
	ok("explicit open view retains effect",b.visible and b.light.visible)
	sim.eyes_open=false
	other.hp_left=other.full
	b._process(.05)
	blocked[0]=false
	b._process(.05)
	ok("repaired building observed without smoke",not b.visible)
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(1 if failed>0 else 0)
