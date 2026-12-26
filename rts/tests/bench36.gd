extends "res://rts/tests/kit.gd"
# Frame rate with 25 tanks and 5 buildings a side in a fight, then the longest frame when buildings
# appear and fall and deposits run out: auto/run.ps1 duel_bench36. Run it alone.
const GATHER=6.
const LONG=30.
var last=0

func _initialize(): go.call_deferred()

func frame()->float:
	await process_frame
	var now=Time.get_ticks_usec()
	var dt=(now-last)/1000. if last else 0.
	last=now
	return dt

# The longest frame in the second and a half that follows an event.
func longest(what:String,event:Callable)->float:
	for i in 40: await frame()
	event.call()
	var worst=0.
	for i in 150: worst=maxf(worst,await frame())
	print("COST longest frame ms ",snappedf(worst,.1)," : ",what)
	return worst

func go():
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	await stage()
	s=Session.new()
	root.add_child(s)
	s.start(world,"duel")
	s.cam.edge_scroll=false
	sim=s.sim
	works=sim.works
	var lists=sim.book.sandbox.tanks
	for team in 2:
		rich(team,5000.,500.)
		for type in ["powerplant","separator","factory","powerplant","separator"]: put(team,type,cell(type,team))
		var side=sim.book.sandbox.armies[team]
		var at=Vector2(side.at[0],side.at[1])
		var face=Vector2(side.face[0],side.face[1]).normalized()
		var right=Vector2(-face.y,face.x)
		var i=of("tank",team).size()
		while of("tank",team).size()<25 and i<60:
			sim.spawn_tank(team,lists[i%lists.size()],at+right*(i%5-2)*4.6-face*(i/5-2)*5.2,face)
			i+=1
	var army=of("tank",0)
	var foes=of("tank",1)
	print("END setup tanks ",army.size()," ",foes.size()," buildings ",of("powerplant").size()+of("separator").size()+of("factory").size())
	var there=Vector2.ZERO
	for u in foes: there+=u.pos()/foes.size()
	# nobody falls during the measure: the load stays full
	for u in army+foes:
		u.body.max_hp*=50.
		u.body.hp=u.body.max_hp
		u.seen_hp=u.body.hp
	s.selection.set_units(army)
	issue(army,{"type":"attack_move","point":there})
	var t=0.
	var times=[]
	while t<GATHER+LONG:
		var dt=await frame()
		t+=dt/1000.
		var mid=Vector2.ZERO
		for u in army: mid+=u.pos()/army.size()
		s.cam.look_at_point(mid.lerp(there,clampf(t/20.,0.,.6)),true)
		s.cam.goal_size=44.
		if t>GATHER and dt>0.:
			times.append(dt)
			if dt>30.: print("slow ms ",snappedf(dt,.1)," at ",snappedf(t,.1))
	times.sort()
	var sum=0.
	for v in times: sum+=v
	var n=maxi(1,times.size()/100)
	var slow=0.
	for v in times.slice(-n): slow+=v
	var shooting=(army+foes).filter(func(u): return u.c.firing).size()
	print("FPS mean ",snappedf(1000.*times.size()/sum,.1)," low1 ",snappedf(1000.*n/slow,.1)," worst frame ms ",snappedf(times[-1],.1)," frames ",times.size()," size ",root.get_texture().get_size()," calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," units ",sim.units.size()," shooting ",shooting)
	# events, seen on the screen
	issue(army,{"type":"stop"})
	var base:Vector2=hq().at
	s.cam.look_at_point(base+hq().get_meta("front")*16.,true)
	s.cam.goal_size=44.
	for i in 120: await frame()
	var made=[]
	for type in ["powerplant","separator","factory"]:
		var c=cell(type)
		if c.x==-999: continue
		await longest("building appears: "+type,func(): made.append(works.raise_building(0,type,works.build.centre(c),maxf(0.,works.build.auto_yaw(0,type,c)),1.)))
		var u=made[-1]
		await longest("building finished: "+type,func():
			u.progress=1.
			u.hp_left=u.full
			u.body.set_build_progress(1.)
			works.finished_building(u))
	for u in made: await longest("building destroyed: "+u.kind,func(): sim.hurt(u,1e9))
	var near=works.deposits.list.filter(func(d): return not d.endless and not d.dead)
	near.sort_custom(func(a,b): return a.at.distance_squared_to(base)<b.at.distance_squared_to(base))
	var picked=near.slice(0,2)
	for d in near.filter(func(x): return x.klass=="huge").slice(0,1): picked.append(d)
	for d in picked:
		s.cam.look_at_point(d.at,true)
		for i in 60: await frame()
		await longest("deposit vanishes: "+d.klass,func(): works.deposits.deplete(d))
	print("COST work inside the frame, ms ",works.costs)
	print("END bench")
	quit()
