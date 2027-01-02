extends "res://rts/tests/kit.gd"
# Expected red on baseline, green with IN02. No bot match.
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
		ok("legal first cell",false)
		quit(2)
		return
	var other=Vector2i(-999,-999)
	var p:Vector2=works.build.centre(c)
	for delta in [Vector2(25,0),Vector2(-25,0),Vector2(0,25),Vector2(0,-25)]:
		var cand=cell("powerplant",0,p+delta,[c])
		if cand.x!=-999 and works.build.centre(cand).distance_to(p)>14.:
			other=cand
			break
	if other.x==-999:
		ok("separated second legal cell",false)
		quit(2)
		return
	var q:Vector2=works.build.centre(other)
	s.cam.look_at_point((p+q)*.5,true)
	var at=screen_at(p)
	var to=screen_at(q)
	if s.controls.ground_at(at)==null or s.controls.ground_at(to)==null:
		ok("test projection",false)
		quit(2)
		return
	s.selection.set_units([b])
	s.controls.place_type="powerplant"
	s.controls.set_mode("place")
	sim.blind=false
	var events=[]
	s.controls.issued.connect(func(_list,o,queued,_ans):
		if o.type=="build": events.append([o.cell,queued]))
	var before=works.build.plans.size()
	s.controls.place(at,true)
	var pending:bool=s.controls.clicked.size()==2 and s.controls.siting.busy
	ok("first Shift click pending",pending)
	if not pending:
		quit(2)
		return
	# No siting step between the two clicks: first must not be overwritten.
	s.controls.place(to,true)
	var until=Time.get_ticks_msec()+5000
	while (not s.controls.clicked.is_empty() or events.size()<2) and Time.get_ticks_msec()<until:
		s.controls.look_round()
	ok("two native build orders in order, not a single overwritten click",events.size()==2 and events[0]==[c,true] and events[1]==[other,true])
	ok("two paid plans",works.build.plans.size()==before+2)
	for i in 16: s.controls.look_round()
	ok("no repeat of submitted clicks",events.size()==2)
	# Leaving placement with pending work must clear all unsubmitted input.
	s.controls.set_mode("")
	s.controls.set_mode("place")
	s.controls.place(at,true)
	s.controls.place(to,true)
	s.controls.set_mode("")
	for i in 16: s.controls.look_round()
	ok("mode exit drops both pending clicks",events.size()==2 and s.controls.clicked.is_empty())
	sim.blind=true
	await close()
	print("END PASS ",passed," BAD ",failed)
	quit(0 if failed==0 else 1)
