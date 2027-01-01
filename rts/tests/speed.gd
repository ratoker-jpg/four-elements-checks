extends "res://rts/tests/kit.gd"
# Where a frame goes: auto/run.ps1 speed <map> <1x1|2x2|ffa> <tanks,tanks> [seconds]. Alone, no other Godot.
# RTS_PLACE=wood: not the middle of the map but the road with the most trees round it.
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
	# metres of shape the meshes may give up (camera.gd): .0426 stands for the picture before brief 181
	if OS.has_environment("RTS_LOSS"): s.cam.loss=float(OS.get_environment("RTS_LOSS"))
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
			# the hours stand still, so nobody tells the sky: without this the night was measured with its lamps out
			sim.daylight=sim.day.daylight()
			s.sky.paint(true)
			if OS.has_environment("RTS_SHOT"):                    # pictures instead of numbers
				for size in [34.,16.]:
					s.cam.size=size
					s.cam.goal_size=size
					await measure("picture",3.)
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(OS.get_environment("RTS_RUN_DIR")+"/match_%s_%d.png"%[hour,size])
				continue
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
var place_=Vector2.INF
func middle()->Vector2:
	if OS.get_environment("RTS_PLACE")!="wood": return sim.field.settle(Vector2(14,14),4.)
	if place_.is_finite(): return place_
	var most=-1
	for r in world.map.roads: for i in range(4,r.line.size()-4,8):
		var p:Vector2=r.line[i]
		if sim.bases.any(func(b): return b!=null and b.at.distance_to(p)<70.): continue
		var n=sim.woods.around(sim.woods.tree_cells,p,34.).size()
		if n>most and sim.field.space(p)>3.:
			most=n
			place_=p
	place_=sim.field.settle(place_,4.)
	print("T wood at ",place_.round()," trees near ",most," on the map ",sim.woods.list.size())
	return place_
# As many tanks as told, in blocks around the middle, each block facing the others.
func crowd(n:int):
	var camps=sim.sides.size()
	var at=middle()
	for team in camps:
		var out=Vector2.from_angle(TAU*team/camps+.6)
		var side=out.orthogonal()
		var have=sim.units_of(team).filter(func(u): return u.kind=="tank").size()
		for i in range(have,n/camps):
			var k=KITS[i%KITS.size()]+[1]
			if OS.has_environment("RTS_KIT"): k=Array(OS.get_environment("RTS_KIT").split(","))      # one kind for all: viking,thunder,0
			var u=sim.spawn_tank(team,[k[0],k[1],int(k[2]),int(k[2])],at+out*(11.+5.*(i/5))+side*((i%5)-2.)*4.4,-out)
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

# How many pieces of steps the match has made: a step is cut into sim.PARTS of them (rts/match.gd frame()).
func pieces_done()->int: return sim.ticks*sim.PARTS+(sim.part-sim.PARTS if sim.part>0 else 0)
const KINDS=["no step","fight","driving and the rest","a whole step or more"]
func kind(from:int,to:int)->int:
	if from==to: return 0
	var a=from%sim.PARTS
	var b=(to-1)%sim.PARTS
	return 3 if to-from>=sim.PARTS or b<a or (a<2 and b>=2) else (1 if b<2 else 2)

func share(list:Array,limit:float)->String:
	return "%d (%.1f%%)"%[list.filter(func(v): return v>limit).size(),100.*list.filter(func(v): return v>limit).size()/maxi(1,list.size())]
func middle_of(list:Array,part:=.5)->float:
	var s_=list.duplicate()
	s_.sort()
	return snappedf(s_[mini(s_.size()-1,int(s_.size()*part))],.01) if s_ else 0.

# The long frames, and which of them carried a piece of a step.
func tell_long(title:String,times:Array,by:Array,own:Array):
	for limit in [TARGET,16.667]:
		var all_=times.filter(func(v): return v>limit).size()
		var with=by.slice(1).map(func(q): return q.filter(func(v): return v>limit).size())
		print("LONG ",title,": over %.1f ms: "%limit,share(times,limit)," of ",times.size(),", with a step under way ",with[0]+with[1]+with[2]," (fight ",with[0],", driving ",with[1],", whole ",with[2],"), without ",all_-with[0]-with[1]-with[2])
	for k in KINDS.size():
		if by[k]: print("STEP ",title,", ",KINDS[k],": frames ",by[k].size(),", median ms ",middle_of(by[k]),", worst 1% ",middle_of(by[k],.99),", over 8.3 ",share(by[k],TARGET),", over 16.7 ",share(by[k],16.667),"; the step itself in them: median ",middle_of(own[k]),", worst 1% ",middle_of(own[k],.99))

# What every piece of a step costs, reckoned one after another with no picture between.
func tell_pieces(title:String):
	if sim.half_done: sim.reckon(sim.PARTS)
	sim.glide.restore()
	var sums=[]
	sums.resize(sim.PARTS)
	sums.fill(0)
	sim.prof.clear()
	for i in 40:
		for p in sim.PARTS:
			var t=Time.get_ticks_usec()
			sim.step_part(p,sim.length())
			sums[p]+=Time.get_ticks_usec()-t
	print("PIECES ",title," ms: ",", ".join(sums.map(func(v): return "%.2f"%(v/40000.))),"; in the last one everything but the driving ","%.2f"%(sim.prof.get("manage",0)/40000.))
	sim.prof.clear()

func measure(title:String,seconds:float):
	var target=middle()
	for i in 200:
		await process_frame
		turn(1./60.)
	s.cam.look_at_point(target,true)
	var times=[]
	var by=[[],[],[],[]]     # the same by what of a step they carried
	var own=[[],[],[],[]]    # the step itself in them, ms
	var made=0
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
			by[made].append(dt*1000.)
			own[made].append((sim.prof.get("fight",0)+sim.prof.get("fleet",0)+sim.prof.get("manage",0))/1000.)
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
		var from=pieces_done()
		turn(minf(dt,.1))
		made=kind(from,pieces_done())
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
	tell_long(title,times,by,own)
	tell_pieces(title)
	var top=worst.keys()
	top.sort_custom(func(a,b): return worst[a]>worst[b])
	if lates:
		var order=late.keys()
		order.sort_custom(func(a,b): return late[a]>late[b])
		print("COST ",title," %d long frames on the average: "%lates,", ".join(order.slice(0,12).map(func(k): return "%s %.2f"%[k,late[k]/1000./lates])))
	if slow: print("COST ",title," long frames: ","; ".join(slow.slice(0,12)))
	if works.costs: print("COST ",title," heavy work ms ",works.costs)
	print("COST ",title," worst frame: ",", ".join(top.slice(0,8).map(func(k): return "%s %.1f"%[k,worst[k]/1000.])))
