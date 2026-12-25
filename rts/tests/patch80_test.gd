extends "res://rts/tests/kit.gd"
# Three repairs after the review (reports/80_review.md, 4, 6, 9): auto/run.ps1 check_patch80 [pause|place|gate, by commas]
const Sight=preload("res://rts/ui/sight.gd")
const Siting=preload("res://rts/siting.gd")
var sight

func _initialize(): go.call_deferred()
func go():
	var args=OS.get_cmdline_user_args()
	var parts=str(args[0]).split(",") if args.size()>0 and args[0]!="" else ["pause","place","gate"]
	await stage()
	for p in parts: await call(p+"_")
	print("END PASS ",passed," BAD ",failed)
	quit()
func begin(kind:="duel"):
	open(kind)
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	sight.set_process(false)
	sight.view.set_process(false)
func end():
	sight.finish()
	await close()
func look(dt:float):
	sight._process(dt)
	sight.view._process(dt)

func pause_():
	begin()
	put(0,"powerplant",cell("powerplant"))
	for i in 60:
		sim.step(DT)
		look(DT)
	var land=sight.view.territory
	var before=[land.clock,land.owned(0).size()]
	sim.paused=true
	for i in 600: look(DT)
	ok("on a pause the ground stands still",land.clock==before[0] and land.owned(0).size()==before[1],"clock %.2f and %.2f, cells %d and %d"%[before[0],land.clock,before[1],land.owned(0).size()])
	sim.paused=false
	for i in 600:
		sim.step(DT)
		look(DT)
	ok("after it the ground goes on",land.clock>before[0]+19. and land.owned(0).size()>before[1],"cells %d"%land.owned(0).size())
	var t=land.clock
	look(3.)
	ok("a long frame moves it no more than the match",absf(land.clock-t-.1)<.001,"%.2f s"%(land.clock-t))
	sim.rate=2.
	t=land.clock
	look(.05)
	ok("a fast match, fast ground",absf(land.clock-t-.1)<.001)
	await end()

# Runs the search as a frame after frame would. Returns [answer, frames].
var shares=[]
func search(q,type:String,c:Vector2i,yaw:=-1.)->Array:
	sim.blind=false
	var n=0
	q.ask(0,type,c,yaw)
	while q.busy and n<4000:
		var t=Time.get_ticks_usec()
		q.step()
		shares.append(Time.get_ticks_usec()-t)
		n+=1
	sim.blind=true
	return [q.shown,n]

func place_():
	begin("duel")
	rich(0,9000.,900.)
	sim.purses[0].tier=3
	for type in ["powerplant","factory","separator"]: put(0,type,cell(type))
	for i in 900:
		sim.step(DT)
		if i%3==0: look(DT*3.)
	var build=works.build
	var home=build.cell_of(hq().at)
	var rng=RandomNumberGenerator.new()
	rng.seed=80
	var same=[0,0]
	var worst_old=0
	var frames=0
	var odd=""
	shares.clear()
	var q=Siting.new(sim)
	for i in 40:
		var type=["powerplant","factory","separator","laboratory"][i%4]
		var c=home+Vector2i(rng.randi_range(-12,12),rng.randi_range(-12,12))
		var t=Time.get_ticks_usec()
		var old=build.nearby(0,type,c)
		var why=build.can_build(0,type,old,-1.,false)
		worst_old=maxi(worst_old,Time.get_ticks_usec()-t)
		q.stop()
		var got=search(q,type,c)
		frames=maxi(frames,got[1])
		if got[0].cell==old and got[0].reason==why: same[0]+=1
		else: odd="%s at %s: %s, was %s; %s / %s"%[type,c,got[0].cell,old,got[0].reason,why]
		same[1]+=1
	var times=shares.duplicate()
	times.sort()
	ok("the search by pieces finds the very same places",same[0]==same[1],"%d of %d %s"%[same[0],same[1],odd])
	print("  at once %.1f ms at worst; by pieces %d shares: half under %.2f ms, 99 of 100 under %.2f, the longest %.2f; %d frames at most"%[worst_old/1000.,times.size(),times[times.size()/2]/1000.,times[int(times.size()*.99)]/1000.,times[-1]/1000.,frames])
	ok("a frame gives the search less than 2 ms (95 of 100; the PC may be busy)",times[int(times.size()*.95)]<2000,"%.2f ms"%(times[int(times.size()*.95)]/1000.))
	# the ghost does not jump: the pointer drives over a busy base in small steps
	q.stop()
	var jumps=0
	var needless=0
	var last=null
	for i in 60:
		var c=home+Vector2i(-6+i/5,4)
		var got=search(q,"powerplant",c)[0]
		if last!=null and got.reason=="" and last.reason=="" and got.cell!=last.cell:
			jumps+=1
			if got.cell!=c and Vector2(got.cell-c).length()>Vector2(last.cell-c).length()-1.+.001 and build.can_build(0,"powerplant",last.cell,-1.,false)=="": needless+=1
		last=got
	ok("it moves only for a place a whole cell nearer",needless==0,"%d moves over 12 cells"%jumps)
	var c=home+Vector2i(-2,4)
	var first=search(q,"factory",c)[0]
	var still=true
	for i in 4:
		q.done_at=-10000
		still=still and search(q,"factory",c)[0].cell==first.cell
	ok("with the pointer still it stands still",still)
	# while it looks the old answer is shown, and a click waits for the new one
	var b=of("builder")[0]
	s.selection.set_units([b])
	s.controls.place_type="powerplant"
	s.controls.set_mode("place")
	var where=screen_at(build.centre(home+Vector2i(0,1)))          # right on the headquarters
	sim.blind=false
	var plans=build.plans.size()
	s.controls.place(where,false)
	ok("a click on a busy place waits",build.plans.size()==plans and s.controls.clicked.size()==2)
	for i in 3000:
		s.controls.look_round()
		if s.controls.clicked.is_empty(): break
	sim.blind=true
	ok("and the building is ordered when the place is found",build.plans.size()==plans+1 and s.controls.mode=="")
	await end()

func gate_():
	begin()
	untie()
	rich(1,5000.,500.)
	var f=put(1,"factory",cell("factory",1))
	var got=works.produce.order_tank(f,"wasp","smoky")
	ok("the enemy builds a tank",got=="",got)
	run(60.,func(): return f.job.mover!=null)
	look(DT)
	var t=f.job.tank
	ok("in the gate, out of our sight, it is hidden",f.job.mover!=null and is_instance_valid(t) and not t.visible)
	var u=sim.spawn_tank(0,["wasp","smoky",0,0],f.at+works.build.front(f.job.yaw)*13.,Vector2.UP)
	if u:
		u.body.max_hp=1e6
		u.body.hp=1e6
		for i in 12:
			f.job.left=maxf(f.job.left,.05)
			sight.eyes()
			sight.view.vision.refresh()
			look(DT)
		ok("under our eyes it is shown",t.visible)
	await end()
func untie():
	for u in sim.units_of(0): if u.combat(): sim.drill.start(u,{"type":"hold"})

# Which piece of the search is the dearest (not a check).
func pieces_():
	begin("duel")
	rich(0,9000.,900.)
	sim.purses[0].tier=3
	for type in ["powerplant","factory","separator"]: put(0,type,cell(type))
	run(30.)
	var b=works.build
	var home=b.cell_of(hq().at)
	var worst={}
	var took=func(name:String,what:Callable):
		var t=Time.get_ticks_usec()
		what.call()
		t=Time.get_ticks_usec()-t
		var w=worst.get(name,[0,0,0])
		worst[name]=[maxi(w[0],t),w[1]+t,w[2]+1]
	var from=hq().at+hq().get_meta("front")*9.
	for x in range(-9,10,2): for y in range(-9,10,2):
		var c=home+Vector2i(x,y)
		var others=[]
		took.call("taken",func(): others.append_array(b.taken()))
		took.call("plainly_no",func(): b.plainly_no(0,"separator",c,others))
		took.call("ground 3 rows",func(): b.ground_rows(b.rect_at(b.centre(c),4.),0,3,{"low":INF,"high":-INF,"steep":false}))
		took.call("ground rest",func(): b.ground_rest(b.rect_at(b.centre(c),4.),{"low":0.,"high":0.,"steep":false}))
		took.call("too_close",func(): b.too_close(0,"separator",c,-1.,others))
		took.call("auto_yaw",func(): b.auto_yaw(0,"separator",c))
		took.call("node_near",func(): sim.field.node_near(b.centre(c)))
		took.call("route",func(): b.reachable(from,b.centre(c)))
	for k in worst: print("  ",k,": worst ",worst[k][0]," us, mean ",worst[k][1]/worst[k][2])
	await end()
