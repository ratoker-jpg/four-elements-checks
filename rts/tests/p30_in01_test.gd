extends "res://rts/tests/kit.gd"
# Expected red on baseline, green with IN01. No bot match.
func _initialize():
	create_timer(200.).timeout.connect(func(): quit(2))
	go.call_deferred()

func go():
	await stage()
	open("duel")
	rich(0,9000.,900.)
	var b=of("builder")[0]
	var c=cell("powerplant")
	if c.x==-999:
		ok("legal test cell",false)
		quit(2)
		return
	var p:Vector2=works.build.centre(c)
	s.selection.set_units([b])
	s.controls.place_type="powerplant"
	s.controls.set_mode("place")
	s.cam.look_at_point(p,true)
	var at=screen_at(p)
	sim.blind=false
	var initial=s.controls.ground_at(at)
	if initial==null:
		ok("initial projection",false)
		quit(2)
		return
	# The real Siting starts on the next step, so the click is pending now.
	s.controls.place(at,false)
	var waiting:bool=s.controls.clicked.size()==2 and s.controls.siting.busy
	ok("click pending",waiting)
	if not waiting:
		quit(2)
		return
	var original:Vector2i=s.controls.siting.asked[2]
	# Reproject the same screen position after changing actual camera focus.
	var displaced=false
	for delta in [Vector2(20,0),Vector2(-20,0),Vector2(0,20),Vector2(0,-20)]:
		s.cam.look_at_point(p+delta,true)
		var other=s.controls.ground_at(at)
		if other!=null and works.build.cell_of(other)!=original:
			displaced=true
			break
	ok("same screen point now maps to a different cell",displaced)
	if not displaced:
		quit(2)
		return
	s.controls.ghost(at)
	ok("pending search keeps event world cell after camera pan",s.controls.siting.asked[2]==original)
	# Bounded drain through actual controller, not an outcome simulation.
	var before=works.build.plans.size()
	var until=Time.get_ticks_msec()+5000
	while not s.controls.clicked.is_empty() and Time.get_ticks_msec()<until:
		s.controls.look_round()
	ok("one native construction plan at original cell",works.build.plans.size()==before+1 and works.build.plans[-1].cell==original)
	sim.blind=true
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(0 if failed==0 else 1)
