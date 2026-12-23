extends "res://rts/tests/kit.gd"
# Where a frame goes: auto/run.ps1 speed <map> <1x1|2x2|ffa> <tanks,tanks> [seconds]. Alone, no other Godot.
# The real match: bots, fog, interface, night lamps. Bases stand, the tanks fight in the middle and nobody falls,
# so the load stays the same. Every part is called by hand in its usual order and timed; "card" is the video card.
const Hud=preload("res://rts/ui/hud.gd")
const Sight=preload("res://rts/ui/sight.gd")
const Bot=preload("res://rts/bot/bot.gd")
const Lobby=preload("res://rts/ui/lobby.gd")
const Contact=preload("res://rts/contact.gd")
const TARGET=8.333
class Timed extends RefCounted:          # stands in for a part of the match
	var part
	var name=""
	var sum={}
	func _init(p,n:String,s:Dictionary):
		part=p
		name=n
		sum=s
	func step(dt:float):
		var t=Time.get_ticks_usec()
		part.step(dt)
		sum[name]=sum.get(name,0)+Time.get_ticks_usec()-t
var sight
var hud
var spent={}             # part -> microseconds since the last frame was closed
var last=0
var all=[]               # every node with work of its own, taken out of the hands of the engine

func _initialize(): go.call_deferred()

func go():
	var args=Array(OS.get_cmdline_user_args()).filter(func(a): return a!="")
	map_name=args[0]
	var preset=args[1]
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.msaa_2d=Viewport.MSAA_4X
	var lobby=Lobby.new()
	lobby.preset(preset)
	for i in lobby.maps.size(): if lobby.maps[i].id==map_name: lobby.map=i
	var sides=lobby.sides()
	var from=Time.get_ticks_msec()
	world=World.new()
	world.map_name=map_name
	world.crew=sides.map(func(q): return q.faction)
	root.add_child(world)
	await world.build()
	print("T load s ",snappedf((Time.get_ticks_msec()-from)/1000.,.1))
	s=Session.new()
	s.day_mode="day"
	root.add_child(s)
	s.start(world,"duel",0,sides.duplicate(true))
	s.cam.edge_scroll=false
	s.text.get_parent().visible=false
	sim=s.sim
	sight=Sight.new()
	root.add_child(sight)
	sight.start(world,sim)
	for team in sides.size(): Bot.join(sim,team,"medium",7+team,["rush","economy","tech"][team%3])
	hud=Hud.new()
	root.add_child(hud)
	hud.start(s,sight.view)
	Contact.light(world.sun,world.cam.environment,Contact.HIGH)
	houses()
	take_apart()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	for n in str(args[2]).split(","):
		crowd(int(n))
		s.cam.look_at_point(middle(),true)
		s.cam.size=46.
		s.cam.goal_size=46.
		# the price of the kinds of shadows: RTS_SHADES=1
		if OS.has_environment("RTS_SHADES"):
			for kind in 3:
				Contact.light(world.sun,world.cam.environment,kind)
				await measure("%s %s %s shadows %s"%[map_name,preset,n,["low","medium","high"][kind]],7.)
			continue
		for hour in ["day","night"]:
			sim.day.mode=hour
			await measure("%s %s %s %s"%[map_name,preset,n,hour],float(args[3]) if args.size()>3 else 8.)
	print("END speed")
	await preload("res://rts/farewell.gd").leave(self)

func houses():
	works=sim.works
	for team in sim.sides.size():
		rich(team,3000.,200.)
		for type in ["powerplant","separator","factory","powerplant"]:
			var c=cell(type,team)
			if c.x!=-999: put(team,type,c)

const KITS=[["viking","twins"],["hunter","smoky"],["wasp","smoky"],["hunter","freeze"],["titan","thunder"],["hornet","railgun"],["viking","flamethrower"],["mammoth","vulcan"],["viking","isida"],["dictator","ricochet"]]
func middle()->Vector2: return sim.field.settle(Vector2(14,14),4.)
# As many tanks as told, in blocks around the middle, each block facing the others.
func crowd(n:int):
	var camps=sim.sides.size()
	var at=middle()
	for team in camps:
		var out=Vector2.from_angle(TAU*team/camps+.6)
		var side=out.orthogonal()
		var have=sim.units_of(team).filter(func(u): return u.kind=="tank").size()
		for i in range(have,n/camps):
			var k=KITS[i%KITS.size()]
			var u=sim.spawn_tank(team,[k[0],k[1],1,1],at+out*(11.+5.*(i/5))+side*((i%5)-2.)*4.4,-out)
			if u: sim.orders.issue(team,[u],{"type":"attack_move","point":at},false)
	for u in sim.units.values():
		if u.combat():
			if u.body.max_hp<1e5:
				u.body.max_hp*=400.
				u.body.hp=u.body.max_hp
			u.seen_hp=u.body.hp
		elif u.hp_left<1e6:
			u.full=1e7
			u.hp_left=1e7
			u.seen_hp=1e7

func take_apart():
	var names={}
	for i in sim.parts.size():
		var p=sim.parts[i]
		var file:String=p.get_script().resource_path.get_file().get_basename()
		sim.parts[i]=Timed.new(p,{"works":"economy","bot":"bots"}.get(file,file),spent)
	all=[["session",s],["sight",sight],["fog",sight.view],["hud",hud],["sky",s.sky]]
	for q in all: q[1].set_process(false)

func pipelines()->int:
	var n=0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]: n+=RenderingServer.get_rendering_info(k)
	return n

func call_(name:String,what:Callable):
	var t=Time.get_ticks_usec()
	what.call()
	spent[name]=spent.get(name,0)+Time.get_ticks_usec()-t

# One frame as the game would run it: the same calls in the same order (session, sky, interface, then sight and fog).
func turn(dt:float):
	call_("match",sim.frame.bind(dt))
	call_("camera, marks",func():
		s.cam.update(minf(dt,.1))
		s.marks.update(dt)
		s.ghost.update())
	s.left-=dt
	if s.left<=0.:
		s.left=.1
		call_("state for the plates",s.ui.refresh)
	call_("sky and lamps",s.sky._process.bind(dt))
	call_("plates",hud._process.bind(dt))
	call_("who is seen",sight._process.bind(dt))
	call_("fog",sight.view._process.bind(dt))

func measure(title:String,seconds:float):
	var target=middle()
	for i in 200:
		await process_frame
		turn(1./60.)
	s.cam.look_at_point(target,true)
	var times=[]
	var sums={}
	var worst={}
	var peak=0.
	var late={}              # the same sums over the long frames alone
	var lates=0
	last=0
	var built=pipelines()
	var slow=[]
	works.costs.clear()
	var t=0.
	var card=0.
	var draw=0.
	var dt=1./120.
	spent.clear()
	sim.prof.clear()
	while t<seconds*1000.:
		await process_frame
		var now=Time.get_ticks_usec()
		if last:
			dt=(now-last)/1e6
			times.append(dt*1000.)
			t+=dt*1000.
			card+=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
			draw+=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
			for k in sim.prof: spent[k]=sim.prof[k]
			for k in spent: sums[k]=sums.get(k,0)+spent[k]
			var mine=0
			for k in ["match","camera, marks","state for the plates","sky and lamps","plates","who is seen","fog"]: mine+=spent.get(k,0)
			sums["the engine and waiting"]=sums.get("the engine and waiting",0)+int(dt*1e6)-mine
			if dt*1000.>TARGET:
				lates+=1
				for k in spent: late[k]=late.get(k,0)+spent[k]
				late["the engine and waiting"]=late.get("the engine and waiting",0)+int(dt*1e6)-mine
			if dt*1000.>peak and times.size()>3:
				peak=dt*1000.
				worst=spent.duplicate()
			if dt>.025:
				var p=pipelines()
				slow.append("%.0f ms at %.1f s, shaders built %d"%[dt*1000.,t/1000.,p-built])
			built=pipelines()
		last=now
		spent.clear()
		sim.prof.clear()
		turn(minf(dt,.1))
	var n=times.size()
	var sorted=times.duplicate()
	sorted.sort()
	var tail=sorted.slice(-maxi(1,n/100))
	var low=0.
	for v in tail: low+=v/tail.size()
	var line=""
	var keys=sums.keys()
	keys.sort_custom(func(a,b): return sums[a]>sums[b])
	for k in keys: line+="%s %.2f, "%[k,sums[k]/1000./n]
	print("FPS ",title,": mean ",snappedf(1000.*n/t,.1)," low1 ",snappedf(1000./low,.1)," worst ms ",snappedf(sorted[-1],.1)," over 8.3 ms ",snappedf(100.*times.filter(func(v): return v>TARGET).size()/n,.1),"% median ms ",snappedf(sorted[n/2],.01)," | card ",snappedf(card/n,.01)," drawing ",snappedf(draw/n,.01)," frames ",n," tanks ",sim.fight.crews.size())
	print("COST ",title,": ",line)
	var top=worst.keys()
	top.sort_custom(func(a,b): return worst[a]>worst[b])
	if lates:
		var order=late.keys()
		order.sort_custom(func(a,b): return late[a]>late[b])
		print("COST ",title," %d long frames on the average: "%lates,", ".join(order.slice(0,12).map(func(k): return "%s %.2f"%[k,late[k]/1000./lates])))
	if slow: print("COST ",title," long frames: ","; ".join(slow.slice(0,12)))
	if works.costs: print("COST ",title," heavy work ms ",works.costs)
	print("COST ",title," worst frame: ",", ".join(top.slice(0,8).map(func(k): return "%s %.1f"%[k,worst[k]/1000.])))
